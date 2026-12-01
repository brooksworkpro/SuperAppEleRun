# Project Memory

## Project
- EleRun is a native SwiftUI iPhone running/walking and heart-fitness app. Exact bundle ID: `app.rork.7j5j2p2uu7hr0fcg8wx53`.
- Project/target folder remains `EleRun Pulse`; user-facing name is EleRun. `project.yml` is authoritative; never edit generated project files.
- User wants neon orange branding, native UI, light/dark appearance, fully free access for now, and evidence-based coaching. Supplied brand image is used verbatim as app icon.
- Blueprint attachments include Rork manifest, 12-week simulation report, and science-source notes, but not original Swift source or screen screenshots.
- User requires reliable background GPS, motion-aware auto-pause, music-ducking voice, Apple Health with manual overrides, lock-screen controls, elevation, scientifically defensible estimates, varied rewards, and separate legal website. Those advanced features are staged in `.superapp/plans/current.md`.

## Decisions
- Initial local experience: Today/Progress/You, visible editable sample journey, make-it-yours reset only via explicit form save, manual/indoor walk/run timer with warm-up and cool-down, saved/editable/deletable workouts, check-ins, measurements, source-backed fitness comparison, local XP/badges, sources/FAQ/email sharing.
- Manual user data is authoritative. No Apple Health, GPS, automatic motion detection, voice, purchases, or fake Pro UI in this first slice. Clearly disclose timer/manual limitations before workout start.
- Default dark palette with orange, lime, purple accents; appearance offers System/Light/Dark.
- Waist step is precisely 0.5 inches. Measurement units are explicit cm/kg/in/m.
- Weekly moderate-equivalent minutes use self-reported overall intensity: light 0×, moderate 1×, vigorous 2×. Goal 150 is WHO/AHA lower adult guideline, not individualized medical prescription.
- Fitness age is an EleRun interpolation of HUNT3 Table 2 sex-specific VO2max means at 25/35/45/55/65/75, bounded to ≤25 / 75+. Explicitly not a validated biological-age equation. Only entered fitness results change it; never synthesize gains from workouts or apply unsupported altitude corrections.
- Read WHO official summary, AHA activity recommendations reviewed January 2024, and Loe et al. 2013 open paper. Supplied notes identify missing originals; don't claim validated coverage of those methods or independent validation from simulation.
- Seven-beat RHR rule is labeled a cautious heuristic. Warning symptoms block workout recommendation; direct symptomatic users toward appropriate care.
- JSON journal in protected Application Support; no Cloud on first build. Preserve unreadable files instead of reseeding or overwriting. Persist active session timestamps to restore elapsed/pause time, without claiming background tracking.
- Original code/screenshots, developer feedback address, legal details/review, full-text research verification, and inactive RevenueCat connection are needed for their corresponding later stages.

## Pitfalls
- Original simulation report is reference, not runnable Swift source or clinical evidence. It contains sequences that may warrant safety review before adopting its engine.
- Do not present a parent-level celebration sheet over an already-presented editor; editors handle saved-result celebrations themselves.
- Do not confuse a missing GPS signal with someone standing still. Future auto-pause needs motion/quality logic and physical-device testing.
