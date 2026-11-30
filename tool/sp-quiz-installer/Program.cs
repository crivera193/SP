using System.ComponentModel;
using System.Diagnostics;
using System.Net.Http.Json;
using System.Security.AccessControl;
using System.Security.Cryptography;
using System.Security.Principal;
using System.ServiceProcess;
using System.Text.Json;
using System.Text.Json.Nodes;

const string serviceName = "SpQuizWorker";
const string displayName = "SP Quiz Worker";
const string productionUrl = "https://bsvcnndqvjizxgnxhxkd.supabase.co";
var programData = Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData);
var installDirectory = Path.Combine(programData, displayName);
var package = AppContext.BaseDirectory;

try
{
    if (args is ["--verify", var source])
    {
        VerifyPayload(source, hashModel: true);
        Console.WriteLine("Verified the worker, Ollama runtime and Qwen model.");
        return 0;
    }
    if (args is ["--verify-enrollment", var sealedFile, var keyFile])
    {
        var secret = Convert.FromHexString(File.ReadAllText(keyFile).Trim());
        try
        {
            var bytes = Unseal(File.ReadAllBytes(sealedFile), secret);
            try { _ = ParseConfig(bytes, productionUrl); }
            finally { CryptographicOperations.ZeroMemory(bytes); }
        }
        finally { CryptographicOperations.ZeroMemory(secret); }
        Console.WriteLine("Verified that the setup code unlocks the production configuration.");
        return 0;
    }
    if (args is ["--export", var destination, var codeFile])
    {
        RequireAdministrator();
        ExportConfiguration(destination, codeFile);
        return 0;
    }
    if (args.Length != 0)
        throw new InvalidOperationException("Open Install SP Quiz Worker.exe to start setup.");

    if (!IsAdministrator())
    {
        using var elevated = Process.Start(new ProcessStartInfo(Environment.ProcessPath!)
        {
            UseShellExecute = true,
            Verb = "runas",
            WorkingDirectory = package
        });
        return 0;
    }

    Console.Title = "Install SP Quiz Worker";
    Console.WriteLine("SP Quiz Worker installation");
    await Install(package);
    Console.WriteLine("Press Enter to close.");
    Console.ReadLine();
    return 0;
}
catch (Win32Exception error) when (error.NativeErrorCode == 1223)
{
    return 1; // The Windows administrator prompt was cancelled.
}
catch (Exception error)
{
    Console.Error.WriteLine(error.Message);
    if (args.Length == 0)
    {
        Console.Error.WriteLine("Press Enter to close.");
        Console.ReadLine();
    }
    return 1;
}

static bool IsAdministrator()
{
    using var identity = WindowsIdentity.GetCurrent();
    return new WindowsPrincipal(identity).IsInRole(WindowsBuiltInRole.Administrator);
}

static void RequireAdministrator()
{
    if (!IsAdministrator())
        throw new UnauthorizedAccessException("Windows administrator approval is required.");
}

static JsonObject ParseConfig(ReadOnlySpan<byte> bytes, string expectedUrl)
{
    // Windows PowerShell 5 can prepend a UTF-8 BOM.
    if (bytes.StartsWith(new byte[] { 0xef, 0xbb, 0xbf }))
        bytes = bytes[3..];
    var config = JsonNode.Parse(bytes)?.AsObject()
        ?? throw new InvalidDataException("The worker configuration is empty.");
    if (!string.Equals(config["supabase_url"]?.GetValue<string>().TrimEnd('/'),
            expectedUrl, StringComparison.OrdinalIgnoreCase)
        || config["model"]?.GetValue<string>() != "qwen3:8b"
        || string.IsNullOrWhiteSpace(config["supabase_key"]?.GetValue<string>())
        || string.IsNullOrWhiteSpace(config["worker_token"]?.GetValue<string>())
        || config["ollama_port"]?.GetValue<int>() is not (>= 1024 and <= 65535))
        throw new InvalidDataException("The sealed configuration does not match the production SP worker.");
    return config;
}

void ExportConfiguration(string destination, string codeFile)
{
    destination = Path.GetFullPath(destination);
    codeFile = Path.GetFullPath(codeFile);
    if (Path.GetRelativePath(destination, codeFile) is var relative
        && !relative.StartsWith(".." + Path.DirectorySeparatorChar, StringComparison.Ordinal)
        && !Path.IsPathRooted(relative))
        throw new InvalidOperationException("Save the setup code outside the installer package.");
    var configuration = File.ReadAllBytes(Path.Combine(installDirectory, "worker.private.json"));
    var key = RandomNumberGenerator.GetBytes(16);
    try
    {
        _ = ParseConfig(configuration, productionUrl);
        var sealedPath = Path.Combine(destination, "payload", "enrollment.bin");
        using (var sealedFile = new FileStream(sealedPath, FileMode.CreateNew, FileAccess.Write))
            sealedFile.Write(Seal(configuration, key));
        using var code = new StreamWriter(new FileStream(codeFile, FileMode.CreateNew, FileAccess.Write));
        code.WriteLine(Convert.ToHexString(key));
    }
    finally
    {
        CryptographicOperations.ZeroMemory(configuration);
        CryptographicOperations.ZeroMemory(key);
    }
}

static byte[] Seal(ReadOnlySpan<byte> plaintext, ReadOnlySpan<byte> key)
{
    var output = new byte[28 + plaintext.Length];
    RandomNumberGenerator.Fill(output.AsSpan(0, 12));
    using var aes = new AesGcm(key, 16);
    aes.Encrypt(output.AsSpan(0, 12), plaintext, output.AsSpan(28), output.AsSpan(12, 16),
        "SP Quiz Worker USB v1"u8);
    return output;
}

static byte[] Unseal(ReadOnlySpan<byte> bytes, ReadOnlySpan<byte> key)
{
    if (bytes.Length is <= 28 or > 65536)
        throw new InvalidDataException("The sealed setup file is damaged.");
    var plaintext = new byte[bytes.Length - 28];
    using var aes = new AesGcm(key, 16);
    aes.Decrypt(bytes[..12], bytes[28..], bytes.Slice(12, 16), plaintext,
        "SP Quiz Worker USB v1"u8);
    return plaintext;
}

static byte[] ReadCode()
{
    Console.Write("Enter the setup code and press Enter. It stays hidden. ");
    var characters = new List<char>(32);
    while (true)
    {
        var input = Console.ReadKey(intercept: true);
        if (input.Key == ConsoleKey.Enter)
            break;
        if (input.Key == ConsoleKey.Backspace && characters.Count > 0)
            characters.RemoveAt(characters.Count - 1);
        else if (Uri.IsHexDigit(input.KeyChar) && characters.Count < 32)
            characters.Add(input.KeyChar);
    }
    Console.WriteLine();
    if (characters.Count != 32)
        throw new InvalidDataException("The setup code must contain 32 characters.");
    return Convert.FromHexString(characters.ToArray());
}

static void VerifyPayload(string source, bool hashModel = false)
{
    var payload = Path.Combine(source, "payload");
    var manifestPath = Path.Combine(payload, "models", "manifests", "registry.ollama.ai",
        "library", "qwen3", "8b");
    if (!File.Exists(Path.Combine(payload, "SpQuizWorker.exe"))
        || !File.Exists(Path.Combine(payload, "ollama", "ollama.exe"))
        || !File.Exists(manifestPath))
        throw new InvalidDataException("The USB payload is incomplete.");

    using var manifest = JsonDocument.Parse(File.ReadAllBytes(manifestPath));
    var model = manifest.RootElement;
    foreach (var layer in model.GetProperty("layers").EnumerateArray().Prepend(model.GetProperty("config")))
    {
        var digest = layer.GetProperty("digest").GetString() ?? "";
        if (!digest.StartsWith("sha256:", StringComparison.Ordinal) || digest.Length != 71
            || !digest[7..].All(Uri.IsHexDigit))
            throw new InvalidDataException("The model manifest contains an invalid digest.");
        var blob = new FileInfo(Path.Combine(payload, "models", "blobs", digest.Replace(':', '-')));
        if (!blob.Exists || blob.Length != layer.GetProperty("size").GetInt64())
            throw new InvalidDataException("The Qwen model is incomplete. Copy the whole USB package again.");
        if (hashModel)
        {
            using var content = blob.OpenRead();
            if (!Convert.ToHexString(SHA256.HashData(content)).Equals(digest[7..], StringComparison.OrdinalIgnoreCase))
                throw new InvalidDataException("The Qwen model checksum does not match the manifest.");
        }
    }
}

async Task Install(string source)
{
    RequireAdministrator();
    if (ServiceController.GetServices().Any(service => service.ServiceName == serviceName)
        || Directory.Exists(installDirectory))
        throw new InvalidOperationException("An SP Quiz Worker installation already exists on this PC.");
    VerifyPayload(source);

    var payload = Path.Combine(source, "payload");
    var key = ReadCode();
    JsonObject config;
    try
    {
        var configBytes = Unseal(File.ReadAllBytes(Path.Combine(payload, "enrollment.bin")), key);
        try { config = ParseConfig(configBytes, productionUrl); }
        finally { CryptographicOperations.ZeroMemory(configBytes); }
    }
    catch (AuthenticationTagMismatchException)
    {
        throw new InvalidDataException("The setup code did not unlock this USB package.");
    }
    finally { CryptographicOperations.ZeroMemory(key); }

    Console.WriteLine("Copying the worker, Ollama and the model to this PC...");
    var stage = Path.Combine(programData, $"SP-Quiz-Worker-Setup-{Guid.NewGuid():N}");
    CreateRestrictedDirectory(stage);
    bool registered = false;
    bool started = false;
    bool movedIntoPlace = false;
    var began = DateTime.Now;
    try
    {
        File.Copy(Path.Combine(payload, "SpQuizWorker.exe"), Path.Combine(stage, "SpQuizWorker.exe"));
        CopyTree(Path.Combine(payload, "ollama"), Path.Combine(stage, "runtime"));
        var models = Path.Combine(stage, "models");
        Directory.CreateDirectory(models);
        var modelsAcl = new DirectoryInfo(models).GetAccessControl();
        modelsAcl.AddAccessRule(Access(WellKnownSidType.LocalServiceSid, FileSystemRights.Modify));
        new DirectoryInfo(models).SetAccessControl(modelsAcl);
        CopyTree(Path.Combine(payload, "models"), models);
        config["ollama_executable"] = Path.Combine(installDirectory, "runtime", "ollama.exe");
        config["ollama_models"] = Path.Combine(installDirectory, "models");
        File.WriteAllText(Path.Combine(stage, "worker.private.json"), config.ToJsonString());
        Directory.Move(stage, installDirectory);
        movedIntoPlace = true;

        if (!EventLog.SourceExists(displayName))
            EventLog.CreateEventSource(displayName, "Application");
        var executable = Path.Combine(installDirectory, "SpQuizWorker.exe");
        ServiceControl("create", serviceName, "binPath=", $"\"{executable}\"", "start=", "auto",
            "obj=", @"NT AUTHORITY\LocalService", "DisplayName=", displayName);
        registered = true;
        ServiceControl("failure", serviceName, "reset=", "86400",
            "actions=", "restart/5000/restart/15000/restart/30000");
        ServiceControl("failureflag", serviceName, "1");
        using var service = new ServiceController(serviceName);
        service.Start();
        started = true;
        service.WaitForStatus(ServiceControllerStatus.Running, TimeSpan.FromSeconds(30));
    }
    catch
    {
        if (!started)
        {
            if (registered)
                ServiceControl("delete", serviceName);
            // Remove only the directory created by this setup run.
            var failedDirectory = Path.GetFullPath(movedIntoPlace ? installDirectory : stage);
            if (Path.GetDirectoryName(failedDirectory) == Path.GetFullPath(programData)
                && Directory.Exists(failedDirectory)
                && (File.GetAttributes(failedDirectory) & FileAttributes.ReparsePoint) == 0)
                Directory.Delete(failedDirectory, recursive: true);
        }
        throw;
    }

    Console.WriteLine("Windows installed the automatic service. Waiting for Ollama and production Supabase...");
    await WaitForReadiness(config["ollama_port"]!.GetValue<int>(), began);
}

static FileSystemAccessRule Access(WellKnownSidType identity, FileSystemRights rights) =>
    new(new SecurityIdentifier(identity, null), rights,
        InheritanceFlags.ContainerInherit | InheritanceFlags.ObjectInherit,
        PropagationFlags.None, AccessControlType.Allow);

static void CreateRestrictedDirectory(string path)
{
    var acl = new DirectorySecurity();
    acl.SetAccessRuleProtection(isProtected: true, preserveInheritance: false);
    acl.AddAccessRule(Access(WellKnownSidType.LocalSystemSid, FileSystemRights.FullControl));
    acl.AddAccessRule(Access(WellKnownSidType.BuiltinAdministratorsSid, FileSystemRights.FullControl));
    acl.AddAccessRule(Access(WellKnownSidType.LocalServiceSid, FileSystemRights.ReadAndExecute));
    new DirectoryInfo(path).Create(acl);
}

static void CopyTree(string source, string destination)
{
    var options = new EnumerationOptions { RecurseSubdirectories = true, AttributesToSkip = FileAttributes.ReparsePoint };
    Directory.CreateDirectory(destination);
    foreach (var file in Directory.EnumerateFiles(source, "*", options))
    {
        var target = Path.Combine(destination, Path.GetRelativePath(source, file));
        Directory.CreateDirectory(Path.GetDirectoryName(target)!);
        File.Copy(file, target);
    }
}

static void ServiceControl(params string[] arguments)
{
    var start = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "sc.exe"))
    {
        UseShellExecute = false,
        CreateNoWindow = true,
        RedirectStandardOutput = true
    };
    foreach (var argument in arguments)
        start.ArgumentList.Add(argument);
    using var process = Process.Start(start) ?? throw new InvalidOperationException("Could not start Windows Service Control Manager.");
    var message = process.StandardOutput.ReadToEnd();
    process.WaitForExit();
    // Never include process arguments or production settings in installer errors.
    if (process.ExitCode != 0)
        throw new InvalidOperationException($"Windows service setup failed with error {process.ExitCode}. {message.Trim()}");
}

static async Task WaitForReadiness(int port, DateTime startedAt)
{
    using var client = new HttpClient { Timeout = TimeSpan.FromSeconds(3) };
    using var log = new EventLog("Application");
    var timeout = Stopwatch.StartNew();
    var connected = false;
    while (timeout.Elapsed < TimeSpan.FromMinutes(2))
    {
        if (!connected)
        {
            for (var index = log.Entries.Count - 1; index >= 0; index--)
            {
                var entry = log.Entries[index];
                if (entry.TimeGenerated < startedAt.AddSeconds(-1))
                    break;
                if (entry.Source == "SP Quiz Worker" && entry.Message.Contains("Subscribed to the private quiz worker channel."))
                {
                    connected = true;
                    break;
                }
            }
        }
        try
        {
            using var state = await client.GetFromJsonAsync<JsonDocument>($"http://127.0.0.1:{port}/api/ps");
            if (connected && state?.RootElement.GetProperty("models").EnumerateArray()
                    .Any(model => model.GetProperty("name").GetString() == "qwen3:8b") == true)
            {
                Console.WriteLine("Ready. Ollama is loaded and the service is connected to production SP.");
                Console.WriteLine("You can close setup and remove the USB drive.");
                return;
            }
        }
        catch (HttpRequestException) { }
        catch (TaskCanceledException) { }
        await Task.Delay(1000);
    }
    throw new InvalidOperationException(
        "The service was installed. Readiness did not verify yet. Open Event Viewer and check the SP Quiz Worker entries.");
}
