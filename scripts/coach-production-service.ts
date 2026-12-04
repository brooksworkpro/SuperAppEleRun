import catalog from './catalog.json' with { type: 'json' };

// Deliberately closed in source. Open briefly only for an authorized production batch.
const expires = 0;
const publicKey = 'pyWCtogyWF4NHi2LbPFy41dT1d0y2/H2BDNY+OxnJeU=';
const voices: Record<string, string> = { sarah: 'EXAVITQu4vr4xnSDxMaL', james: 'iP95p4xoKVk53GoZ742B' };
type Recording = { id: string; text: string };
const scripts: Record<string, Map<string, string>> = Object.fromEntries(
  Object.entries(catalog.voices).map(([voice, library]) => [voice,
    new Map(library.recordings.map((line: Recording) => [line.id, line.text]))])
);
const digest = async (text: string): Promise<string> => [...new Uint8Array(
  await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text))
)].map(value => value.toString(16).padStart(2, '0')).join('');

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method !== 'POST') return new Response('Not found', { status: 404 });
  const body = await req.text();
  if (body.length > 1_000_000) return new Response('Too large', { status: 413 });
  try {
    const key = await crypto.subtle.importKey('raw', Uint8Array.from(atob(publicKey), c => c.charCodeAt(0)), 'Ed25519', false, ['verify']);
    const signature = Uint8Array.from(atob(req.headers.get('x-production-signature') ?? ''), c => c.charCodeAt(0));
    if (!await crypto.subtle.verify('Ed25519', key, signature, new TextEncoder().encode(body))) {
      return new Response('Unauthorized', { status: 401 });
    }
    const data = JSON.parse(body);
    if (Date.now() > expires || !Number.isFinite(data.timestamp) || Math.abs(Date.now() - data.timestamp) > 60_000) {
      return new Response('Expired', { status: 401 });
    }
    const apiKey = Deno.env.get('ELEVENLABS_API_KEY');
    if (!apiKey) return Response.json({ error: 'Voice-service key not configured' }, { status: 503 });
    const headers = { 'xi-api-key': apiKey, 'Content-Type': 'application/json' };
    if (data.action === 'status') {
      const response = await fetch('https://api.elevenlabs.io/v1/user/subscription', { headers });
      const subscription = await response.json();
      return Response.json({ billingAvailable: response.ok, tier: subscription.tier,
        used: subscription.character_count, limit: subscription.character_limit,
        remaining: response.ok ? subscription.character_limit - subscription.character_count : null,
        version: catalog.version, voices: Object.fromEntries(Object.entries(scripts).map(([voice, lines]) => [voice, lines.size])) });
    }
    const text = scripts[data.voice]?.get(data.id);
    const voiceID = voices[data.voice];
    if (!text || !voiceID) return new Response('Unknown recording', { status: 400 });
    if (data.action === 'transcribe') {
      if (typeof data.audio !== 'string' || data.audio.length > 900_000) return new Response('Invalid audio', { status: 400 });
      const audio = Uint8Array.from(atob(data.audio), c => c.charCodeAt(0));
      const form = new FormData();
      form.append('file', new Blob([audio], { type: 'audio/mpeg' }), 'coach.mp3');
      form.append('model_id', 'scribe_v1');
      form.append('language_code', 'eng');
      form.append('tag_audio_events', 'false');
      const response = await fetch('https://api.elevenlabs.io/v1/speech-to-text', {
        method: 'POST', headers: { 'xi-api-key': apiKey }, body: form, signal: AbortSignal.timeout(85_000)
      });
      if (!response.ok) return Response.json({ error: 'Audio transcription failed', status: response.status }, { status: response.status });
      const result = await response.json();
      return Response.json({ voice: data.voice, id: data.id, expected: text, transcription: result.text });
    }
    if (data.action !== 'render') return new Response('Unknown operation', { status: 400 });
    const response = await fetch('https://api.elevenlabs.io/v1/text-to-speech/' + voiceID + '?output_format=mp3_44100_128', {
      method: 'POST', headers, body: JSON.stringify({ text, model_id: 'eleven_multilingual_v2',
        voice_settings: { stability: 0.5, similarity_boost: 0.75, style: 0, use_speaker_boost: true, speed: 1 } }),
      signal: AbortSignal.timeout(85_000)
    });
    if (!response.ok) {
      const detail = await response.json().catch(() => ({}));
      return Response.json({ error: detail.detail?.status ?? 'Voice generation failed', message: detail.detail?.message ?? '' }, { status: response.status });
    }
    return new Response(response.body, { headers: { 'Content-Type': 'audio/mpeg', 'Cache-Control': 'no-store',
      'X-Coach-Voice': data.voice, 'X-Coach-Text-SHA256': await digest(text) } });
  } catch {
    return Response.json({ error: 'Production request failed' }, { status: 500 });
  }
});
