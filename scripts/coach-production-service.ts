import catalog from './catalog.json' with { type: 'json' };

// Deliberately closed in source. Open briefly only for an authorized production batch.
const expires = 0;
const publicKey = 'pyWCtogyWF4NHi2LbPFy41dT1d0y2/H2BDNY+OxnJeU=';
// Pedro and Olivia are Latin American Voice Library speakers; each
// supplies both language variants through the multilingual model.
const voices: Record<string, string> = {
  sarah: 'EXAVITQu4vr4xnSDxMaL', james: 'iP95p4xoKVk53GoZ742B',
  pedro: 'Dn7kHvEWEQXbRGLGqWJV', pedro_es: 'Dn7kHvEWEQXbRGLGqWJV',
  olivia: 'DFsSziEcElk6CchtHxRP', olivia_es: 'DFsSziEcElk6CchtHxRP',
  roger: 'CwhRBWXzGAHq8TQ4Fs17', alice: 'Xb7hH8MSUJpSbSDYk0k2'
};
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
    if (data.action === 'voices') {
      const search = typeof data.search === 'string' ? data.search.trim().slice(0, 60) : '';
      const url = search
        ? 'https://api.elevenlabs.io/v1/shared-voices?page_size=30&search=' + encodeURIComponent(search)
        : 'https://api.elevenlabs.io/v2/voices?page_size=100';
      const response = await fetch(url, { headers, signal: AbortSignal.timeout(30_000) });
      if (!response.ok) return Response.json({ error: 'Voice discovery failed', status: response.status }, { status: response.status });
      const result = await response.json();
      return Response.json({ hasMore: result.has_more, voices: (result.voices ?? []).map((voice: any) => ({
        id: voice.voice_id, name: voice.name, category: voice.category, labels: voice.labels,
        language: voice.language, accent: voice.accent, gender: voice.gender, description: voice.description,
        noticePeriod: voice.notice_period, freeUsersAllowed: voice.free_users_allowed,
        publicOwner: voice.public_owner_id
      })) });
    }
    const text = scripts[data.voice]?.get(data.id);
    const voiceID = voices[data.voice];
    if (!text || !voiceID) return new Response('Unknown recording', { status: 400 });
    if (data.action === 'recover') {
      // Read-only recovery after an interrupted downloader; never bill twice
      // for a render whose response may have been lost.
      const historyResponse = await fetch('https://api.elevenlabs.io/v1/history?page_size=1000&voice_id=' + voiceID, {
        headers, signal: AbortSignal.timeout(30_000)
      });
      if (!historyResponse.ok) return Response.json({ error: 'History recovery unavailable', status: historyResponse.status }, { status: historyResponse.status });
      const history = await historyResponse.json();
      const item = history.history?.find((item: any) => item.text === text && item.voice_id === voiceID
        && item.model_id === 'eleven_multilingual_v2' && item.date_unix * 1000 > Date.now() - 7_200_000);
      if (!item) return new Response(null, { status: 204 });
      const response = await fetch('https://api.elevenlabs.io/v1/history/' + encodeURIComponent(item.history_item_id) + '/audio', {
        headers, signal: AbortSignal.timeout(30_000)
      });
      if (!response.ok) return Response.json({ error: 'History audio unavailable', status: response.status }, { status: response.status });
      return new Response(response.body, { headers: { 'Content-Type': 'audio/mpeg', 'Cache-Control': 'no-store',
        'X-Coach-Voice': data.voice, 'X-Coach-Text-SHA256': await digest(text) } });
    }
    if (data.action === 'transcribe') {
      if (typeof data.audio !== 'string' || data.audio.length > 900_000) return new Response('Invalid audio', { status: 400 });
      const audio = Uint8Array.from(atob(data.audio), c => c.charCodeAt(0));
      const form = new FormData();
      form.append('file', new Blob([audio], { type: 'audio/mpeg' }), 'coach.mp3');
      form.append('model_id', 'scribe_v1');
      form.append('language_code', data.voice.endsWith('_es') ? 'spa' : 'eng');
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
