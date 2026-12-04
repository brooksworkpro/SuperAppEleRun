import { readFileSync, writeFileSync } from 'node:fs';
const files = ['scripts/coach-transitions.txt', 'scripts/coach-encouragement.txt'];
const counts = {};
const lines = files.flatMap(file => readFileSync(file, 'utf8').trim().split('\n')).map(raw => {
  const separator = raw.indexOf('|');
  if (separator < 1) throw new Error(`Invalid script: ${raw}`);
  const cue = raw.slice(0, separator), text = raw.slice(separator + 1);
  const number = counts[cue] = (counts[cue] ?? 0) + 1;
  return { id: `v2_${cue}_${String(number).padStart(3, '0')}`, cue, text };
});
if (lines.length !== 450) throw new Error(`Expected 450 distinct scripts, got ${lines.length}`);
if (new Set(lines.map(line => line.text.toLowerCase())).size !== 450) throw new Error('Duplicate script');
if (lines.some(line => line.text.length > 180)) throw new Error('Long cue');
const characters = lines.reduce((sum, line) => sum + line.text.length * 2, 0);
if (characters > 100_000) throw new Error('Production exceeds the conservative character budget');
writeFileSync('EleRun/Resources/CoachLibrary.json', JSON.stringify({ version: 2, lines }, null, 2) + '\n');
console.log(JSON.stringify({ scripts: lines.length, recordings: lines.length * 2, charactersBothCoaches: characters, counts }, null, 2));
