using System.Diagnostics;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Net.NetworkInformation;
using System.Net.WebSockets;
using System.Text.Json;
using System.Text.RegularExpressions;
using Microsoft.Win32.SafeHandles;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Logging.EventLog;

var builder = Host.CreateApplicationBuilder();
builder.Services.AddWindowsService(options => options.ServiceName = "SpQuizWorker");
builder.Logging.AddEventLog(options => options.SourceName = "SP Quiz Worker");
builder.Logging.AddFilter<EventLogLoggerProvider>(null, LogLevel.Information);
builder.Services.AddSingleton(WorkerConfiguration.Load(
    args.SingleOrDefault() ?? Path.Combine(AppContext.BaseDirectory, "worker.private.json")));
builder.Services.AddHostedService<QuizWorker>();
await builder.Build().RunAsync();

internal sealed record WorkerConfiguration(
    Uri SupabaseUrl, string SupabaseKey, string WorkerToken,
    string OllamaExecutable, string OllamaModels, int OllamaPort, string Model)
{
    public static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web)
    {
        PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower
    };

    public static WorkerConfiguration Load(string path)
    {
        var result = JsonSerializer.Deserialize<WorkerConfiguration>(File.ReadAllText(path), Json)
            ?? throw new InvalidDataException("Missing worker configuration.");
        if (result.SupabaseUrl.Scheme != Uri.UriSchemeHttps && !result.SupabaseUrl.IsLoopback)
            throw new InvalidDataException("Remote Supabase requires HTTPS.");
        if (!Path.IsPathFullyQualified(result.OllamaExecutable) || !File.Exists(result.OllamaExecutable)
            || !Path.IsPathFullyQualified(result.OllamaModels) || !Directory.Exists(result.OllamaModels)
            || result.OllamaPort is < 1024 or > 65535
            || string.IsNullOrWhiteSpace(result.WorkerToken) || string.IsNullOrWhiteSpace(result.SupabaseKey)
            || string.IsNullOrWhiteSpace(result.Model))
            throw new InvalidDataException("Missing model, absolute runtime path, port, or Supabase credential.");
        return result;
    }
}

internal sealed class QuizWorker(WorkerConfiguration config, ILogger<QuizWorker> logger) : BackgroundService
{
    private static readonly JsonSerializerOptions Json = WorkerConfiguration.Json;
    private static readonly object OutputSchema = new
    {
        type = "object",
        properties = new { statement = new { type = "string" }, answer = new { type = "boolean" } },
        required = new[] { "statement", "answer" },
        additionalProperties = false
    };
    private readonly SemaphoreSlim pending = new(0, 1);
    private readonly HttpClient supabase = new() { BaseAddress = config.SupabaseUrl, Timeout = TimeSpan.FromSeconds(6) };
    private readonly HttpClient ollama = new()
    {
        BaseAddress = new Uri($"http://127.0.0.1:{config.OllamaPort}"),
        Timeout = TimeSpan.FromSeconds(15)
    };
    private int chatCalls;
    private Process? process;
    private SafeFileHandle? processGroup;

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        supabase.DefaultRequestHeaders.Add("apikey", config.SupabaseKey);
        supabase.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", config.WorkerToken);
        using var stopping = CancellationTokenSource.CreateLinkedTokenSource(stoppingToken);
        var connection = Listen(stopping.Token);
        try
        {
            while (!stoppingToken.IsCancellationRequested)
            {
                try
                {
                    await EnsureModel(stoppingToken);
                    // Notification normally wakes this immediately. The timeout
                    // recovers missed notifications and expired database leases.
                    await pending.WaitAsync(TimeSpan.FromSeconds(3), stoppingToken);
                    while (await Claim(stoppingToken) is { } job)
                        await Generate(job, stoppingToken);
                }
                catch (Exception failure) when (!stoppingToken.IsCancellationRequested &&
                    failure is HttpRequestException or TimeoutException or TaskCanceledException)
                {
                    logger.LogWarning("Quiz worker will retry after {Type}.", failure.GetType().Name);
                    await Task.Delay(TimeSpan.FromSeconds(2), stoppingToken);
                }
            }
        }
        catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested) { }
        catch (Exception failure)
        {
            logger.LogError("Quiz worker exhausted recovery after {Type}.", failure.GetType().Name);
            StopOllama();
            Environment.Exit(1); // Enable configured SCM recovery.
        }
        finally
        {
            await stopping.CancelAsync();
            try { await connection; }
            finally { StopOllama(); }
        }
    }

    private void Wake()
    {
        if (pending.CurrentCount == 0) pending.Release();
    }

    private async Task Listen(CancellationToken token)
    {
        var endpoint = new UriBuilder(config.SupabaseUrl)
        {
            Scheme = config.SupabaseUrl.Scheme == "https" ? "wss" : "ws",
            Path = "/realtime/v1/websocket",
            Query = "apikey=" + Uri.EscapeDataString(config.SupabaseKey) + "&vsn=1.0.0"
        }.Uri;
        while (!token.IsCancellationRequested)
        {
            try
            {
                using var socket = new ClientWebSocket();
                using var session = CancellationTokenSource.CreateLinkedTokenSource(token);
                using var connect = CancellationTokenSource.CreateLinkedTokenSource(session.Token);
                connect.CancelAfter(TimeSpan.FromSeconds(8));
                await socket.ConnectAsync(endpoint, connect.Token);
                await Send(socket, "realtime:sp-quiz-worker", "phx_join", new
                {
                    config = new
                    {
                        broadcast = new { self = false, ack = false },
                        presence = new { enabled = false },
                        postgres_changes = Array.Empty<object>(),
                        @private = true
                    },
                    access_token = config.WorkerToken
                }, "join", connect.Token);
                var heartbeat = Heartbeat(socket, session.Token);
                try
                {
                    bool joined = false;
                    while (!token.IsCancellationRequested)
                    {
                        using var messageTimeout = CancellationTokenSource.CreateLinkedTokenSource(session.Token);
                        messageTimeout.CancelAfter(joined ? TimeSpan.FromSeconds(35) : TimeSpan.FromSeconds(8));
                        using var message = await Receive(socket, messageTimeout.Token);
                        var frame = message.RootElement;
                        string? kind = frame.GetProperty("event").GetString();
                        if (kind is "phx_error" or "phx_close")
                            throw new WebSocketException("Realtime channel closed.");
                        if (kind == "phx_reply" && frame.GetProperty("ref").GetString() == "join")
                        {
                            joined = frame.GetProperty("payload").GetProperty("status").GetString() == "ok";
                            if (!joined) throw new WebSocketException("Realtime rejected the private worker channel.");
                            logger.LogInformation("Subscribed to the private quiz worker channel.");
                            Wake();
                        }
                        if (kind == "broadcast" && joined
                            && frame.GetProperty("payload").GetProperty("event").GetString() == "quiz-request")
                            Wake();
                    }
                }
                finally
                {
                    await session.CancelAsync();
                    socket.Abort();
                    try { await heartbeat; }
                    catch (OperationCanceledException) when (session.IsCancellationRequested) { }
                }
            }
            catch (OperationCanceledException) when (token.IsCancellationRequested) { return; }
            catch (Exception failure) when (failure is WebSocketException or HttpRequestException
                or OperationCanceledException or JsonException or KeyNotFoundException or InvalidOperationException)
            {
                logger.LogWarning("Realtime disconnected ({Type}); reconnecting.", failure.GetType().Name);
            }
            try { await Task.Delay(TimeSpan.FromSeconds(2), token); }
            catch (OperationCanceledException) when (token.IsCancellationRequested) { return; }
        }
    }

    private static async Task Heartbeat(ClientWebSocket socket, CancellationToken token)
    {
        using var timer = new PeriodicTimer(TimeSpan.FromSeconds(15));
        int sequence = 0;
        try
        {
            while (await timer.WaitForNextTickAsync(token))
                await Send(socket, "phoenix", "heartbeat", new { }, $"h{++sequence}", token);
        }
        catch (WebSocketException) { socket.Abort(); }
    }

    private static Task Send(ClientWebSocket socket, string topic, string kind, object payload, string reference,
        CancellationToken token) => socket.SendAsync(
            new ArraySegment<byte>(JsonSerializer.SerializeToUtf8Bytes(
                new { topic, @event = kind, payload, @ref = reference }, Json)),
            WebSocketMessageType.Text, true, token);

    private static async Task<JsonDocument> Receive(ClientWebSocket socket, CancellationToken token)
    {
        using var frame = new MemoryStream();
        var buffer = new byte[4096];
        WebSocketReceiveResult result;
        do
        {
            result = await socket.ReceiveAsync(new ArraySegment<byte>(buffer), token);
            if (result.MessageType != WebSocketMessageType.Text || frame.Length + result.Count > 65536)
                throw new WebSocketException("Invalid realtime frame.");
            frame.Write(buffer, 0, result.Count);
        } while (!result.EndOfMessage);
        return JsonDocument.Parse(frame.ToArray());
    }

    private async Task EnsureModel(CancellationToken token)
    {
        if (process is null || process.HasExited)
        {
            process?.Dispose();
            if (IPGlobalProperties.GetIPGlobalProperties().GetActiveTcpListeners()
                .Any(address => address.Port == config.OllamaPort))
                throw new InvalidOperationException("The configured Ollama port is occupied.");
            var start = new ProcessStartInfo(config.OllamaExecutable, "serve")
            {
                UseShellExecute = false, CreateNoWindow = true
            };
            start.Environment["OLLAMA_HOST"] = $"127.0.0.1:{config.OllamaPort}";
            start.Environment["OLLAMA_MODELS"] = config.OllamaModels;
            start.Environment["OLLAMA_NO_CLOUD"] = "1";
            start.Environment["OLLAMA_KEEP_ALIVE"] = "-1";
            process = Process.Start(start) ?? throw new InvalidOperationException("Ollama did not start.");
            processGroup ??= OllamaProcessGroup.Create();
            OllamaProcessGroup.Add(processGroup, process);
            logger.LogInformation("Started the dedicated Ollama process with PID {Pid}.", process.Id);
            for (int check = 0; check < 40; ++check)
            {
                try { await Loaded(token); break; }
                catch (HttpRequestException) when (!process.HasExited)
                { await Task.Delay(150, token); }
            }
        }
        if (await Loaded(token)) return;
        using var warm = await ollama.PostAsJsonAsync("/api/generate",
            new { model = config.Model, keep_alive = -1, options = new { num_ctx = 4096 } }, Json, token);
        warm.EnsureSuccessStatusCode();
        if (!await Loaded(token)) throw new InvalidOperationException("The model did not remain loaded.");
        logger.LogInformation("Model {Model} is resident and ready.", config.Model);
    }

    private async Task<bool> Loaded(CancellationToken token)
    {
        using var state = await ollama.GetFromJsonAsync<JsonDocument>("/api/ps", Json, token);
        return state!.RootElement.GetProperty("models").EnumerateArray()
            .Any(entry => entry.GetProperty("name").GetString() == config.Model);
    }

    private void StopOllama()
    {
        processGroup?.Dispose();
        processGroup = null;
        if (process is null) return;
        if (!process.HasExited)
        {
            process.Kill(entireProcessTree: true);
            process.WaitForExit(3000);
        }
        process.Dispose();
        process = null;
    }

    private async Task<T?> Rpc<T>(string action, object body, CancellationToken token)
    {
        using var response = await supabase.PostAsJsonAsync("/rest/v1/rpc/" + action, body, Json, token);
        response.EnsureSuccessStatusCode();
        return await response.Content.ReadFromJsonAsync<T>(Json, token);
    }

    private Task<QuizJob?> Claim(CancellationToken token) =>
        Rpc<QuizJob>("sp_quiz_claim_for_review", new { }, token);

    private Task<bool> Finish(QuizJob job, QuizOutput? output, CancellationToken token) =>
        Rpc<bool>("sp_quiz_generation_finish",
            new { attempt_id = job.Id, claim_token = job.Token, statement = output?.Statement, expected = output?.Answer }, token);

    private static readonly object ChoiceSchema = new
    {
        type = "object",
        properties = new
        {
            question = new { type = "string" },
            choices = new { type = "array", items = new { type = "string" }, minItems = 4, maxItems = 4 },
            correct_answer = new { type = "string" }
        },
        required = new[] { "question", "choices", "correct_answer" },
        additionalProperties = false
    };

    private async Task<T?> AskModel<T>(object schema, string instruction, string prompt, CancellationToken token)
        where T : class
    {
        ++chatCalls;
        using var response = await ollama.PostAsJsonAsync("/api/chat", new
        {
            model = config.Model, think = false, stream = false, keep_alive = -1,
            format = schema, options = new { num_ctx = 4096, num_predict = 256, temperature = 0.55 },
            messages = new[] { new { role = "system", content = instruction }, new { role = "user", content = prompt } }
        }, Json, token);
        response.EnsureSuccessStatusCode();
        using var envelope = await response.Content.ReadFromJsonAsync<JsonDocument>(Json, token);
        try
        {
            return JsonSerializer.Deserialize<T>(
                envelope!.RootElement.GetProperty("message").GetProperty("content").GetString() ?? "", Json);
        }
        catch (JsonException) { return null; }
    }

    private static readonly string[] QuestionStyles =
    [
        "Ask a concise knowledge question.",
        "Describe a short concrete situation and ask the player to identify the answer.",
        "Turn a detail in the evidence into a clue and ask the player to interpret it."
    ];

    private static readonly object ReviewSchema = new
    {
        type = "object",
        properties = new { answer = new { type = "string" } },
        required = new[] { "answer" },
        additionalProperties = false
    };

    // These calculation templates assign operands per attempt. Preserve their
    // labels in player-visible text even when the model omits them from its draft.
    private static string CalculationGivens(string wording)
    {
        var lenses = Regex.Match(wording, @"\b(\d+(?:\.\d+)?)\s*[x×]\s+eyepiece\b.*?\b(\d+(?:\.\d+)?)\s*[x×]\s+objective\b",
            RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
        if (lenses.Success)
            return $"The eyepiece is {lenses.Groups[1].Value}× and the objective is {lenses.Groups[2].Value}×.";
        var ph = Regex.Matches(wording, @"\bpH\s+(\d+(?:\.\d+)?)\b", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
        if (ph.Count == 2)
            return $"Solution A has pH {ph[0].Groups[1].Value}. Solution B has pH {ph[1].Groups[1].Value}.";
        return "";
    }

    private async Task<bool> GenerateChoice(QuizJob job, CancellationToken token)
    {
        var topic = job.Topic!;
        var rules = topic.Rules;
        if (rules.Options is not { Length: 4 } || string.IsNullOrWhiteSpace(rules.Correct)) return false;
        string givens = rules.Form == "fact" ? CalculationGivens(rules.Wording) : "";
        var prompt = JsonSerializer.Serialize(new
        {
            evidence = topic.Evidence, stem = rules.Wording.Replace("{value}", "____"), givens,
            options = rules.Options, correct_answer = rules.Correct
        }, Json);
        bool directQuestion = rules.Form == "fact";
        string instruction = directQuestion
            ? QuestionStyles[Random.Shared.Next(QuestionStyles.Length)] +
              " Write one stand-alone interrogative ending with a question mark. " +
              "Use the reference stem only to identify the target and any assigned inputs. " +
              "For a calculation, state the inputs, keep their relationships and units, and ask for the unknown. " +
              "For a concept, use a clue or situation supported by the evidence. " +
              "Never complete the reference sentence, include blanks, or reveal the answer in the question."
            : "Write one four-option multiple-choice quiz item. Use the supplied stem with its single ____ blank.";
        if (givens.Length > 0)
            instruction = "The player will first see the exact givens supplied here. Write only the short question " +
                "to follow those givens. Ask for the unknown indicated by the stem. Preserve the direction of " +
                "comparisons. Use the labels from the givens and omit numbers from the question itself. End with ?.";
        var result = await AskModel<ChoiceOutput>(ChoiceSchema, instruction +
            " Include exactly the four supplied options in any order, and identify the correct option by its exact text.",
            prompt, token);
        if (result is not { Question: { Length: >= 5 and <= 300 }, Choices.Length: 4 }
            || result.CorrectAnswer != rules.Correct
            || !result.Choices.Order(StringComparer.Ordinal).SequenceEqual(rules.Options.Order(StringComparer.Ordinal))) return false;
        string question = result.Question.Trim();
        if (directQuestion)
        {
            string answer = rules.Correct.Trim();
            // Compare numeric answers across forms such as 100000 and 100,000.
            string searchable = Regex.Replace(question, @"(?<=[0-9]),(?=[0-9]{3}(?:[^0-9]|$))", "");
            string normalizedAnswer = Regex.Replace(answer, @"(?<=[0-9]),(?=[0-9]{3}(?:[^0-9]|$))", "");
            string answerPattern = @"(?<![\p{L}\p{N}])" + Regex.Escape(normalizedAnswer) + @"(?![\p{L}\p{N}])";
            if (!question.EndsWith('?') || question.Contains("__") || question.Contains("{value}") ||
                Regex.IsMatch(searchable, answerPattern, RegexOptions.IgnoreCase | RegexOptions.CultureInvariant))
            {
                logger.LogInformation("Retrying quiz {Attempt}: the draft needs a direct question with the answer withheld.", job.Id);
                return false;
            }
        }
        if (givens.Length > 0)
        {
            // A model may repeat an assigned number but must not invent a new input.
            const string number = @"\d+(?:\.\d+)?";
            var inputs = Regex.Matches(givens, number).Select(m => m.Value).ToHashSet();
            if (Regex.Matches(question, number).Any(m => !inputs.Contains(m.Value))) return false;
            question = givens + " " + question;
            if (question.Length > 300) return false;
        }
        // Preserve the assigned binary operand used to avoid repeated exercises.
        if (rules.Form == "binary" && !question.Equals(
            rules.Wording.Replace("{value}", "____"), StringComparison.OrdinalIgnoreCase)) return false;
        var choices = result.Choices.ToArray();
        Random.Shared.Shuffle(choices);
        var review = await AskModel<ChoiceReview>(ReviewSchema,
            "Solve the item as a player using only the visible question, choices, and standard subject knowledge. " +
            "Return the exact text of the sole supported choice. Return an empty answer if it is ambiguous, " +
            "incorrect, unsupported, gives the answer away, or needs information missing from the question.",
            JsonSerializer.Serialize(new { question, choices }, Json), token);
        if (review?.Answer != result.CorrectAnswer)
        {
            logger.LogInformation("Retrying quiz {Attempt}: the player-view review did not recover the expected answer.", job.Id);
            return false;
        }
        return await Rpc<bool>("sp_quiz_publish_reviewed_choices", new
        {
            attempt_id = job.Id, claim_token = job.Token, question,
            options = result.Choices, correct_answer = result.CorrectAnswer
        }, token);
    }

    private async Task<bool> GenerateLegacy(QuizJob job, CancellationToken token)
    {
        var challenge = QuizChallenge.FromTopic(job.Topic!);
        var output = await AskModel<QuizOutput>(OutputSchema,
            "Write one short True/False statement and its boolean answer. Use only the supplied claim and wording.",
            challenge.Prompt, token);
        return challenge.Accepts(output) && await Finish(job, output, token);
    }

    private async Task Generate(QuizJob job, CancellationToken token)
    {
        chatCalls = 0;
        var clock = Stopwatch.StartNew();
        var format = job.Football ? "four-choice" : "legacy";
        for (int retry = 0; retry < 3 && job.Topic != null; ++retry)
        {
            bool published = job.Football ? await GenerateChoice(job, token) : await GenerateLegacy(job, token);
            if (published)
            {
                logger.LogInformation("Published {Format} quiz {Attempt} in {Elapsed} ms after {Calls} Ollama call(s).",
                    format, job.Id, clock.ElapsedMilliseconds, chatCalls);
                return;
            }
        }
        await Finish(job, null, token);
        logger.LogWarning("No eligible {Format} item published for {Attempt} (topic supplied: {HasTopic}).",
            format, job.Id, job.Topic != null);
    }
}

internal sealed record QuizJob(Guid Id, Guid Token, string TeamId, QuizTopic? Topic, bool Football);
internal sealed record ChoiceReview(string Answer);
internal sealed record ChoiceOutput(string Question, string[] Choices, string CorrectAnswer);
internal sealed record QuizTopic(string Evidence, QuizRules Rules);
internal sealed record QuizRules(string Form, string Wording, string Pattern, string? Correct, string? Decoy, string[]? Options);
internal sealed record QuizOutput(string Statement, bool Answer);

internal sealed record QuizChallenge(string Prompt, string Pattern, bool Answer)
{
    public static QuizChallenge FromTopic(QuizTopic topic)
    {
        var rules = topic.Rules;
        bool answer = Random.Shared.Next(2) == 0;
        string input = "";
        string correct = rules.Correct ?? "";
        string decoy = rules.Decoy ?? "";
        if (rules.Form == "binary")
        {
            int number = Random.Shared.Next(16, 256);
            input = Convert.ToString(number, 2);
            correct = number.ToString(System.Globalization.CultureInfo.InvariantCulture);
            decoy = (number + Random.Shared.Next(1, 8)).ToString(System.Globalization.CultureInfo.InvariantCulture);
        }
        else if (rules.Form != "fact" || correct.Length == 0 || decoy.Length == 0 || correct == decoy)
            throw new InvalidDataException("Invalid quiz topic rules.");
        string value = answer ? correct : decoy;
        string wording = rules.Wording.Replace("{input}", input).Replace("{value}", value);
        string pattern = rules.Pattern.Replace("{input}", Regex.Escape(input)).Replace("{value}", Regex.Escape(value));
        return new QuizChallenge(
            $"{topic.Evidence} State the proposed claim in the specified form: {wording} Answer: {answer}.",
            pattern, answer);
    }

    public bool Accepts(QuizOutput? output) => output is { Statement.Length: >= 5 and <= 200 }
        && output.Answer == Answer
        && Regex.IsMatch(output.Statement.Trim(), $"\\A(?:{Pattern})\\z",
            RegexOptions.IgnoreCase | RegexOptions.CultureInvariant, TimeSpan.FromMilliseconds(50));
}
