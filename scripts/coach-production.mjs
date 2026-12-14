import { generateKeyPairSync, sign, createPublicKey, createHash } from 'node:crypto';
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
// The production function (coach-production-service.ts) runs wherever the owner hosts it.
const endpoint = process.env.COACH_PRODUCTION_ENDPOINT;
async function request(payload) {
  if (!endpoint) throw new Error('Set COACH_PRODUCTION_ENDPOINT to the coach production function URL');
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
} else if (command === 'voices') {
  console.log(JSON.stringify(await (await request({ action: 'voices', search: process.argv[3] })).json(), null, 2));
} else if (command === 'generate' || command === 'recover') {
  const manifest = JSON.parse(readFileSync('EleRun/Resources/CoachLibrary.json', 'utf8'));
  if (manifest.version !== 3) throw new Error('Expected per-coach v3 catalog');
  const chosenVoice = process.argv[4];
  const chosenCue = process.argv[5];
  if (chosenVoice && chosenVoice !== 'all' && !manifest.voices[chosenVoice]) throw new Error('Unknown production voice');
  if (chosenCue && Object.values(manifest.voices).some(catalog => !catalog.cues[chosenCue]?.length)) {
    throw new Error('Unknown production cue');
  }
  const tasks = Object.entries(manifest.voices)
    .filter(([voice]) => !chosenVoice || chosenVoice === 'all' || voice === chosenVoice)
    .flatMap(([voice, catalog]) => catalog.recordings
      .filter(line => !chosenCue || catalog.cues[chosenCue].includes(line.id))
      .map(line => ({ line, voice })));
  const pending = tasks.filter(({ line, voice }) => !existsSync(join(privateDir, 'raw', `${voice}_${line.id}.mp3`)));
  const limit = process.argv[3] ? Number(process.argv[3]) : pending.length;
  if (!Number.isInteger(limit) || limit < 0 || limit > pending.length) throw new Error('Invalid file limit');
  const output = join(privateDir, 'raw');
  mkdirSync(output, { recursive: true });
  let index = 0, completed = 0, failed = false;
  console.log(JSON.stringify({ plannedFiles: pending.length, plannedCharacters: pending.reduce((sum, task) => sum + task.line.text.length, 0) }));
  const worker = async () => {
    while (!failed && index < limit) {
      const { line, voice } = pending[index++];
      const path = join(output, `${voice}_${line.id}.mp3`);
      try {
        const response = await request({ action: command === 'recover' ? 'recover' : 'render', voice, id: line.id });
        if (response.status === 204) {
          console.log(JSON.stringify({ notPreviouslyRendered: line.id, voice }));
          continue;
        }
        const expectedHash = createHash('sha256').update(line.text).digest('hex');
        if (response.headers.get('x-coach-voice') !== voice || response.headers.get('x-coach-text-sha256') !== expectedHash) {
          throw new Error('Recording does not match this coach and script');
        }
        const bytes = Buffer.from(await response.arrayBuffer());
        if (bytes.length < 1500 || !response.headers.get('content-type')?.includes('audio/mpeg')) throw new Error('Invalid recording');
        writeFileSync(`${path}.partial`, bytes);
        renameSync(`${path}.partial`, path);
        completed++;
        if (completed % 20 === 0 || limit <= 4) console.log(JSON.stringify({ completed, id: line.id, voice }));
      } catch (error) {
        failed = true;
        console.error(JSON.stringify({ failed: line.id, voice, error: error.message }));
      }
    }
  };
  await Promise.all([worker(), worker(), worker()]);
  console.log(JSON.stringify({ completed, skipped: tasks.length - pending.length, failed }));
  if (failed) process.exitCode = 1;
} else if (command === 'verify-words') {
  const manifest = JSON.parse(readFileSync('EleRun/Resources/CoachLibrary.json', 'utf8'));
  const results = [];
  const chosenCue = process.argv.slice(3).find(argument => !argument.startsWith('--'));
  const cues = chosenCue ? [chosenCue] : ['start_easy', 'sample'];
  if (chosenCue && Object.values(manifest.voices).some(catalog => !catalog.cues[chosenCue]?.length)) {
    throw new Error('Unknown transcription cue');
  }
  const voiceArgument = process.argv.find(argument => argument.startsWith('--voices='));
  const selectedVoices = voiceArgument?.slice('--voices='.length).split(',');
  if (selectedVoices?.some(voice => !manifest.voices[voice])) throw new Error('Unknown transcription voice');
  const normalize = text => text.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '').replace(/[^a-z0-9]/g, '');
  for (const [voice, library] of Object.entries(manifest.voices)) {
    if (selectedVoices && !selectedVoices.includes(voice)) continue;
    for (const cue of cues) {
      const id = library.cues[cue][0];
      const expected = library.recordings.find(line => line.id === id).text;
      const audio = readFileSync(`EleRun/Resources/Voice/${voice}_${id}.mp3`).toString('base64');
      const result = await (await request({ action: 'transcribe', voice, id, audio })).json();
      if (result.expected !== expected) throw new Error('Cloud and bundled script differ');
      const matches = normalize(result.transcription) === normalize(expected);
      results.push({ ...result, matches });
      console.log(JSON.stringify({ voice, cue, expected, transcription: result.transcription, matches }));
    }
  }
  const transcriptName = chosenCue ? `transcripts-v3-${chosenCue}.json` : 'transcripts-v3.json';
  writeFileSync(join(privateDir, transcriptName), JSON.stringify(results, null, 2) + '\n');
  if (results.some(result => !result.matches)) throw new Error('Spoken words need review');
} else {
  throw new Error('Choose public-key, status, generate [fileLimit], or verify-words.');
}
