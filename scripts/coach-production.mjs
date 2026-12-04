import { generateKeyPairSync, sign, createPublicKey } from 'node:crypto';
import { readFileSync, writeFileSync, existsSync, mkdirSync, renameSync } from 'node:fs';
import { join } from 'node:path';

// Only the throwaway public verification key leaves this ignored directory.
const privateDir = '.superapp/reference/voice-production';
mkdirSync(privateDir, { recursive: true, mode: 0o700 });
const keyPath = join(privateDir, 'signing.pem');
if (!existsSync(keyPath)) {
  const { privateKey } = generateKeyPairSync('ed25519');
  writeFileSync(keyPath, privateKey.export({ type: 'pkcs8', format: 'pem' }), { mode: 0o600 });
}
const privateKey = readFileSync(keyPath);
const command = process.argv[2];
const endpoint = 'https://jvfeufxbkhisfsnlqzmk.supabase.co/functions/v1/coach-production';
async function request(payload) {
  const body = JSON.stringify({ ...payload, timestamp: Date.now() });
  const signature = sign(null, Buffer.from(body), privateKey).toString('base64');
  const response = await fetch(endpoint, {
    method: 'POST', headers: { 'Content-Type': 'application/json', 'X-Production-Signature': signature },
    body, signal: AbortSignal.timeout(100_000)
  });
  if (!response.ok) {
    const detail = (await response.text()).slice(0, 500);
    throw new Error(`HTTP ${response.status}: ${detail}`);
  }
  return response;
}
if (command === 'public-key') {
  console.log(createPublicKey(privateKey).export({ type: 'spki', format: 'der' }).subarray(-32).toString('base64'));
} else if (command === 'status') {
  console.log(JSON.stringify(await (await request({ action: 'status' })).json(), null, 2));
} else if (command === 'generate') {
  const manifest = JSON.parse(readFileSync('EleRun/Resources/CoachLibrary.json', 'utf8'));
  const tasks = manifest.lines.flatMap(line => ['sarah', 'james'].map(voice => ({ line, voice })));
  const limit = process.argv[3] ? Number(process.argv[3]) : tasks.length;
  if (!Number.isInteger(limit) || limit < 1 || limit > tasks.length) throw new Error('Invalid file limit');
  // Preserve raw downloads separately. Only decoded, loudness-checked audio is promoted to the app.
  const output = join(privateDir, 'raw');
  const bundled = 'EleRun/Resources/Voice';
  mkdirSync(output, { recursive: true });
  let index = 0, completed = 0, skipped = 0, failed = false;
  const expectedChars = manifest.lines.reduce((sum, l) => sum + l.text.length * 2, 0);
  console.log(JSON.stringify({ plannedFiles: tasks.length, plannedCharacters: expectedChars }));
  const worker = async () => {
    while (!failed && index < Math.min(tasks.length, limit)) {
      const { line, voice } = tasks[index++];
      const name = `${voice}_${line.id}.mp3`;
      const path = join(output, name);
      if ([path, join(bundled, name)].some(file => existsSync(file) && readFileSync(file).length > 1500)) {
        skipped++; continue;
      }
      try {
        const response = await request({ action: 'render', voice, id: line.id });
        const bytes = Buffer.from(await response.arrayBuffer());
        if (bytes.length < 1500) throw new Error('Empty or truncated recording');
        writeFileSync(`${path}.partial`, bytes);
        renameSync(`${path}.partial`, path);
        completed++;
        if (completed % 20 === 0 || limit <= 4) console.log(JSON.stringify({ completed, skipped, id: line.id, voice }));
      } catch (error) {
        failed = true;
        console.error(JSON.stringify({ failed: line.id, voice, error: error.message }));
      }
    }
  };
  await Promise.all([worker(), worker(), worker()]);
  console.log(JSON.stringify({ completed, skipped, failed }));
  if (failed) process.exitCode = 1;
} else {
  throw new Error('Choose public-key, status, or generate [fileLimit].');
}
