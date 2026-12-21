import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync, existsSync, mkdirSync, copyFileSync, renameSync, readdirSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';

// Production-only tooling. Raw audio and receipts are ignored, never bundled.
const root = '.superapp/reference/voice-production';
const raw = join(root, 'raw');
const normalized = join(root, 'normalized');
const bundled = 'EleRun/Resources/Voice';
const ffmpeg = process.env.FFMPEG_PATH ?? join(root, 'tools/node_modules/ffmpeg-static/ffmpeg');
const receiptPath = join(root, 'audio-receipts.json');
const reportPath = join(root, 'audio-validation.json');
const verifyOnly = process.argv.includes('--verify');
const availableOnly = process.argv.includes('--available');
const manifest = JSON.parse(readFileSync('EleRun/Resources/CoachLibrary.json', 'utf8'));
if (manifest.version !== 3 || Object.keys(manifest.voices).sort().join(',') !== 'alice,james,olivia,olivia_es,pedro,pedro_es,roger,sarah') {
  throw new Error('Invalid per-coach production manifest');
}
const voiceArgument = process.argv.find(argument => argument.startsWith('--voices='));
const selectedVoices = voiceArgument?.slice('--voices='.length).split(',');
if (selectedVoices?.some(voice => !manifest.voices[voice])) throw new Error('Unknown delivery voice');
const cueArgument = process.argv.find(argument => argument.startsWith('--cue='));
const selectedCue = cueArgument?.slice('--cue='.length);
if (cueArgument && (!selectedCue || Object.values(manifest.voices).some(library => !library.cues[selectedCue]?.length))) {
  throw new Error('Unknown delivery cue');
}
if ((selectedVoices || selectedCue) && process.argv.includes('--prune-previous')) {
  throw new Error('Pruning requires verification of the entire manifest, not selected voices or cues');
}
const allTasks = Object.entries(manifest.voices).flatMap(([voice, library]) => library.recordings.map(line => ({ voice, line })));
const expectedNames = new Set(allTasks.map(({ voice, line }) => `${voice}_${line.id}.mp3`));
if (allTasks.length !== expectedNames.size) throw new Error('Duplicate production recording');
const tasks = allTasks.filter(({ voice, line }) =>
  (!selectedVoices || selectedVoices.includes(voice))
  && (!selectedCue || manifest.voices[voice].cues[selectedCue].includes(line.id))
);
for (const dir of [raw, normalized]) mkdirSync(dir, { recursive: true });
const receipts = existsSync(receiptPath) ? JSON.parse(readFileSync(receiptPath, 'utf8')) : {};
const hash = file => createHash('sha256').update(readFileSync(file)).digest('hex');
const atomicJSON = (path, data) => {
  writeFileSync(`${path}.partial`, JSON.stringify(data, null, 2) + '\n');
  renameSync(`${path}.partial`, path);
};
function run(args) {
  const result = spawnSync(ffmpeg, ['-hide_banner', '-nostdin', '-nostats', ...args], {
    encoding: 'utf8', timeout: 90_000, maxBuffer: 1024 * 1024
  });
  if (result.error || result.status !== 0) throw new Error(result.error?.message ?? result.stderr.slice(-1600));
  return result.stderr;
}
function measure(file) {
  const output = run(['-xerror', '-i', file, '-af', 'loudnorm=I=-18:TP=-2:LRA=7:print_format=json', '-f', 'null', '-']);
  const json = output.match(/\{\s*"input_i"[\s\S]*?\}/)?.[0];
  const time = output.match(/Duration: (\d+):(\d+):([\d.]+)/);
  if (!json || !time || !/44100 Hz, mono/.test(output)) throw new Error(`Invalid MP3 format: ${file}`);
  const stats = JSON.parse(json);
  const seconds = Number(time[1]) * 3600 + Number(time[2]) * 60 + Number(time[3]);
  if (seconds < 0.5 || seconds > 20 || !Number.isFinite(Number(stats.input_i)) || Number(stats.input_i) < -40) {
    throw new Error(`Silent or unexpected-duration recording: ${file}`);
  }
  return { ...stats, seconds };
}
function checkFinal(stats, name) {
  if (Math.abs(Number(stats.input_i) + 18) > 1.2 || Number(stats.input_tp) > -1) {
    throw new Error(`Loudness outside delivery bounds: ${name} (${stats.input_i} LUFS, ${stats.input_tp} dBTP)`);
  }
}
let processed = 0, reused = 0;
const missing = [], validated = [], hashes = new Set();
for (const { voice, line } of tasks) {
    if (!/^v3_[a-f0-9]{24}$/.test(line.id)) throw new Error('Invalid recording ID');
    const name = `${voice}_${line.id}.mp3`;
    const source = join(raw, name), destination = join(bundled, name);
    if (verifyOnly) {
      if (!existsSync(destination)) { missing.push(name); continue; }
      const stats = measure(destination), finalHash = hash(destination);
      checkFinal(stats, name);
      if (hashes.has(finalHash)) throw new Error(`Duplicate audio: ${name}`);
      hashes.add(finalHash);
      validated.push({ name, seconds: stats.seconds, lufs: Number(stats.input_i), truePeak: Number(stats.input_tp) });
      continue;
    }
    const receipt = receipts[name];
    if (receipt && existsSync(source) && existsSync(destination)
      && hash(source) === receipt.rawHash && hash(destination) === receipt.finalHash) { reused++; continue; }
    // A delivery copy is never a substitute for an untouched source recording.
    if (!existsSync(source)) { missing.push(name); continue; }
    const stats = measure(source);
    // Level from measured speech loudness and gently limit peaks with lookahead.
    // Unlike loudnorm's <3s fallback, this also levels the short change cues.
    // Always render from the untouched raw source, never a delivery copy.
    const output = join(normalized, name);
    let gain = -18 - Number(stats.input_i), final;
    for (let attempt = 0; attempt < 8; attempt++) {
      const filter = `aresample=192000,volume=${gain}dB,alimiter=limit=0.794328:attack=5:release=60:level=false:latency=true`;
      run(['-y', '-xerror', '-i', source, '-map_metadata', '-1', '-af', filter,
        '-ar', '44100', '-ac', '1', '-codec:a', 'libmp3lame', '-b:a', '64k', output]);
      final = measure(output);
      if (Math.abs(Number(final.input_i) + 18) <= 1.2 && Number(final.input_tp) <= -1) break;
      // Re-measure the encoded delivery copy, compensating from raw if needed.
      gain = Math.max(-20, Math.min(20, gain + (-18 - Number(final.input_i))));
    }
    checkFinal(final, name);
    if (Math.abs(final.seconds - stats.seconds) > 0.15) throw new Error(`Duration changed: ${name}`);
    copyFileSync(output, `${destination}.partial`);
    renameSync(`${destination}.partial`, destination);
    receipts[name] = {
      rawHash: hash(source), finalHash: hash(destination), seconds: final.seconds,
      lufs: Number(final.input_i), truePeak: Number(final.input_tp), normalization: 'gain-limited--18LUFS--2dBTP-v1'
    };
    atomicJSON(receiptPath, receipts);
    processed++;
    if (processed % 50 === 0) console.log(JSON.stringify({ processed, reused, name }));
}
const summary = { expected: tasks.length, processed, reused, verified: validated.length, missing: missing.length };
if (verifyOnly) atomicJSON(reportPath, { ...summary, recordings: validated, missingFiles: missing });
console.log(JSON.stringify(summary));
if (missing.length && !availableOnly) throw new Error(`Missing ${missing.length} recordings; first: ${missing[0]}`);
if (process.argv.includes('--prune-previous')) {
  if (!verifyOnly || missing.length) throw new Error('Verify the complete replacement before pruning');
  // The separately delivered openings and moments belong to their CSV scripts.
  // Only retire obsolete IDs from this manifest's production namespace.
  const retired = readdirSync(bundled).filter(name =>
    /^(sarah|james|pedro|pedro_es|olivia|olivia_es|roger|alice)_v3_[a-f0-9]{24}\.mp3$/.test(name)
    && !expectedNames.has(name));
  for (const name of retired) unlinkSync(join(bundled, name));
  console.log(JSON.stringify({ removedRetiredRecordings: retired.length }));
}
