import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';

const sources = {
  sarah: 'scripts/Sarah_Voice_Lines.txt', james: 'scripts/James_Voice_Lines.txt',
  pedro: 'scripts/James_Voice_Lines.txt', pedro_es: 'scripts/Spanish_Voice_Lines.txt',
  olivia: 'scripts/Sarah_Voice_Lines.txt', olivia_es: 'scripts/Spanish_Voice_Lines.txt',
  roger: 'scripts/James_Voice_Lines.txt', alice: 'scripts/Sarah_Voice_Lines.txt'
};
const cueNames = [
  'warmup', 'start_easy', 'jog', 'jog_again', 'walk', 'walk_earned', 'cooldown', 'done',
  'paused', 'resumed', 'easy_reminder', 'almost', 'auto_paused', 'auto_resumed', 'sample',
  'form_posture', 'form_breath', 'form_strides', 'form_arms', 'form_look', 'encourage_1',
  'encourage_4', 'encourage_5', 'encourage_6', 'encourage_7', 'encourage_8', 'encourage_9',
  'encourage_10', 'encourage_11', 'encourage_12', 'encourage_13', 'encourage_15', 'encourage_16',
  'comeback', 'effort_high', 'halfway', 'hill', 'hydrate', 'indoor_start', 'one_minute',
  'talk_test', 'general', 'walk_encouragement', 'jog_encouragement', 'warmup_encouragement',
  'cooldown_encouragement'
];
const voices = {};
for (const [voice, path] of Object.entries(sources)) {
  const sections = {};
  let cue;
  for (const raw of readFileSync(path, 'utf8').split(/\r?\n/)) {
    const text = raw.trim();
    if (!text || /^(SARAH|JAMES) \(/.test(text)) continue;
    const heading = text.match(/^=== ([a-z_0-9]+) ===$/);
    if (heading) {
      cue = heading[1];
      if (!cueNames.includes(cue) || sections[cue]) throw new Error(`Invalid/duplicate cue: ${voice}/${cue}`);
      sections[cue] = [];
      continue;
    }
    if (!cue || text.length > 180) throw new Error(`Invalid spoken line in ${path}`);
    sections[cue].push(text);
  }
  // The attachments omit this existing cue. Reuse only supplied closing-walk
  // sentences that remain true during cool-down, without announcing a new phase.
  const closingIndexes = [2, 3, 7, 8, 9];
  sections.cooldown_encouragement = closingIndexes.map(index => sections.cooldown[index]);
  if (cueNames.some(name => !sections[name]?.length)) throw new Error(`Missing cue for ${voice}`);
  const recordings = new Map();
  const cues = {};
  for (const name of cueNames) {
    cues[name] = [...new Set(sections[name])].map(text => {
      const id = 'v3_' + createHash('sha256').update(text, 'utf8').digest('hex').slice(0, 24);
      if (recordings.has(id) && recordings.get(id).text !== text) throw new Error('Recording ID collision');
      recordings.set(id, { id, text });
      return id;
    });
  }
  voices[voice] = { recordings: [...recordings.values()], cues };
}
const manifest = { version: 3, voices };
const characters = Object.values(voices).reduce((sum, voice) => sum + voice.recordings.reduce((s, line) => s + line.text.length, 0), 0);
if (characters > 100_000) throw new Error('Production exceeds the character budget');
writeFileSync('EleRun/Resources/CoachLibrary.json', JSON.stringify(manifest, null, 2) + '\n');
console.log(JSON.stringify({ characters, voices: Object.fromEntries(Object.entries(voices).map(([voice, library]) => [voice, {
  recordings: library.recordings.length,
  cues: Object.fromEntries(Object.entries(library.cues).map(([cue, ids]) => [cue, ids.length]))
}])) }, null, 2));
