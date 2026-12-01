# Project Memory

## Project
- EleRun is a native SwiftUI iPhone running/walking and heart-fitness app. Exact bundle ID: `app.rork.7j5j2p2uu7hr0fcg8wx53`.
- Project/target folder remains `EleRun Pulse`; user-facing name is EleRun. `project.yml` is authoritative; never edit generated project files.
- User wants neon orange branding, native UI, light/dark appearance, fully free access for now, and evidence-based coaching. Supplied brand image is used verbatim as app icon.
- Visual preference: premium, elegant, high-end “Tesla of cardio apps,” never cartoony/playful. Real-feeling sophisticated awards, generous spacing, minimal runner presentation and restrained effects; design-only requests must preserve working functionality.
- Blueprint attachments: Rork manifest, 12-week simulation report, science-source notes, and a follow-up set of original app screenshots. Original Swift source has not been supplied.
- Screenshots define Today/Plan/Health/Awards/You, near-black rounded cards, large thin glowing orange/blue cardio-age ring, measurement steppers, dot-rating check-in, collectible medals and runner customization.
- Advanced GPS, voice, Apple Health, lock-screen and legal-web requirements remain staged in `.superapp/plans/current.md`.

## Decisions
- Local experience now uses five native tabs: Today, Plan, Health, Awards, You. Plan contains editable/deletable workout history and a seven-day schedule; Health contains actual entered data and native Charts trends; Awards has filterable requirement-based badges and runner customization.
- Visible editable sample journey. Make-it-yours clears sample history only after explicit form save. Never import screenshot personal values into the saved profile or overwrite existing data.
- Manual/indoor walk-run timer with warm-up/cool-down and manual pause/resume. Run days and 20/30/45/60-minute duration are editable profile preferences. Session snapshots its chosen duration; old sessions without that field remain 20 minutes. Longer durations are preferences, not scientifically personalized prescriptions. Pause plan only changes scheduled days to rest days, not stored history.
- Manual user data is authoritative. No Apple Health, GPS, automatic motion detection, voice, purchases, Pro UI, or inactive toggles pretending these work. Disclose timer/manual limitations before start. No feedback email until developer provides one.
- Near-black/white palette with ember orange, emerald, blue and violet. System/Light/Dark persisted. Display units support imperial and metric; waist always explicitly inches with precisely 0.5-inch steps. Internal values remain cm/kg/in/m/km for compatibility.
- Profile and separate measurements views share saved profile. Measurements include home elevation and optional blood pressure. Check-in captures overall/energy/sleep/mood, recovery, resting HR, optional measurements and symptoms; optional body measurements also update the profile when saved. Warning symptoms block workouts. RHR baseline and individual check-in readings remain distinct.
- Optional new Codable fields preserve old journal decoding. New local runner/unit preferences live in optional SavedState.preferences. Do not turn these into required fields without backward decoding support.
- Weekly moderate-equivalent minutes use self-reported whole-workout intensity: light 0×, moderate 1×, vigorous 2×. Goal 150 is WHO/AHA lower adult guideline, not individualized medical prescription.
- Fitness age is an EleRun interpolation of HUNT3 Table 2 sex-specific VO2max means at 25/35/45/55/65/75, bounded to ≤25 / 75+. Not a validated biological-age equation. Only entered fitness results change it; no synthetic workout gains or altitude correction.
- Read WHO official summary, AHA activity guidance and Loe et al. 2013 open paper. Supplied notes identify missing originals; don't claim validated coverage or simulation-as-clinical-validation.
- Seven-beat RHR rule is a cautious heuristic. Warning symptoms prompt appropriate seek-care guidance.
- JSON journal uses protected Application Support storage. Preserve unreadable files instead of reseeding/overwriting. Session timestamps restore elapsed/pause time without claiming background tracking. This remains an intentionally single-device app, no Cloud needed for these features.
- XP retains 5 per active minute and 500 per level. Awards derive from saved entries: distance, sessions, check-ins, heart minutes, time, calendar events, comebacks and levels. No medically desirable resting-HR or BP values are rewarded. Fixed-date calendar badges use local dates; seasonal labels use Northern Hemisphere months. Counts are not copied from screenshots.
- Awards use a restrained gallery, precision-cut medal silhouettes, a shared photoreal brushed-metal material, fine engraved rims, muted alloy finishes and no animated glows. Rendering lives in AwardEmblem.swift; catalog identity, requirements, earned logic and saved data stay unchanged.
- Runner customizer keeps all persisted headwear/eyewear/body-color/glow selections and unlock levels. Uses the actual alpha-cutout runner-cutout.png (the original JPEG had a baked checkerboard); no podium, radial backdrop or floating animation. Glow is a subtle accent beneath the runner, not a global theme or alternate app icon. Awards links to customization without a mascot hero. Locks show requirements when tapped, no paywalls.
- One consolidated medical line on You. Source details/limitations stay in relevant fitness/science contexts; do not copy repeated screenshot disclaimers everywhere.

## Pitfalls
- Original simulation report is reference, not runnable Swift or clinical evidence; review safety/progression inconsistencies before adopting its engine.
- Do not present a parent celebration sheet over an already-presented editor. Editors own result celebrations.
- Do not confuse missing GPS with standing still. Future auto-pause requires motion/quality logic and physical-device testing.
- Screenshots are references, not artwork to embed as screens. Never copy their Apple Health Connected/Pro states into unimplemented integrations.
