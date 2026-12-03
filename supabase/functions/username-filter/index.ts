import { AllProfanity } from "npm:allprofanity@2.4.0";

const filter = new AllProfanity();
filter.clearList();
filter.loadLanguage("english");
filter.loadLanguage("spanish");

function allowsUsername(name: string): boolean {
  if (!/^[a-z][a-z0-9_]{2,19}$/.test(name)) return false;
  const candidates = new Set([name]);
  for (const part of name.split("_")) {
    candidates.add(part);
    candidates.add(part.replace(/^\d+|\d+$/g, ""));
  }
  for (const candidate of candidates) {
    if (candidate && filter.check(candidate)) return false;
  }
  return true;
}

Deno.serve(async (request) => {
  if (request.method !== "POST") return new Response(null, { status: 405 });
  // Postgres sends the canonical ASCII handle as plain text.
  const reader = request.body?.getReader();
  if (!reader) return new Response(null, { status: 400 });
  const bytes = new Uint8Array(20);
  let size = 0;
  while (true) {
    const { value, done } = await reader.read();
    if (done) break;
    if (value.length + size > bytes.length) {
      await reader.cancel();
      return new Response(null, { status: 413 });
    }
    bytes.set(value, size);
    size += value.length;
  }
  const name = new TextDecoder().decode(bytes.subarray(0, size));
  return Response.json(allowsUsername(name));
});
