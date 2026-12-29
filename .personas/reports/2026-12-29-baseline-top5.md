# Playhouse Persona Panel — Top 5 Priorities (2026-12-29 · baseline)

## Session Summary
- **Date & Session:** 2026-12-29 (`2026-12-29-2220-baseline`)
- **Evaluated Build:** Git commit `ede4012` (`main`), roadmap-blind factual snapshot + Docker headless Godot captures (8 UI/world screenshots `01`–`08` + 9-second `race_clip.mp4` at 4 FPS).
- **Panel Composition (7 Personas, 35 Verified Vote Points):**
  - **Active Weekly Users (4):** Leo (`Gemini Helium High`), Marta (`Gemini Neon Medium`), Devon (`Gemini Helium High`), Kenji (`Gemini Helium High`)
  - **First-Time Testers (3):** Priya (`Gemini Helium High`), Claire (`Gemini Neon Medium`), Tom (`Gemini Neon Medium`)
- **Key Live-Surface Observation:** On commit `ede4012`, Playhouse ships **`0` built-in scenes** and defaults to `Live Mix`, causing the primary `Pick & Play` → `Scenes` tab (`02_deck_scenes.png`) to open onto an empty white canvas (*"No saved scenes yet. Lock any combo in Pick & Play and tap 'Save Mix' above!"*) beneath 9 filter chips, and causing scene-ID lookups (`builtin-tv-rainbow`, `builtin-police-sunset`, `builtin-bedroom-shelf`) in `capture_persona_snapshot.gd` to stay on the rolled `Live Mix` (`Kid's Bedroom`) state. Every single persona independently flagged the blank `Scenes` front door as a dealbreaker.

---

## Top 5 Ranked Requests

### 1. Populate `Pick & Play` → `Scenes` With Curated One-Tap Visual Picture Cards (Including a Quiet Bedtime Row)
- **Tag & Backing:** `[FIX / ADD]` · `[DEALBREAKER]` · **10 pts (7/7 voters)** — `P-LEO-1` (5), `P-MARTA-1` (4), `P-CLAIRE-1` (1)
- **Concrete Request:**
  1. **Ship Curated Built-In Starter Scenes (Zero Blank Front Door):** Replace the empty `Scenes` tab (`02_deck_scenes.png`) with 6–10 tested, ready-to-launch one-tap **visual picture cards** (real world/lighting thumbnails + plain 2–3 word titles) spanning genuine worlds, modes, and finales: Ocean Splash, Sunset Stunts, Night Patrol, Monster Jumps, Bedroom Shelf, at least one **mechanically distinct physics stress-test**, and a dedicated **Quiet / Bedtime Calm** row (siren-free, gentle pacing).
  2. **Hide Dead Filters Until Populated:** Don't display 9 filter chips (`My Scenes`, `Favorites`, `Community`, etc.) over an empty state; only surface user-library chips once content exists, and tuck `Live Mix` randomizer jargon (`Roll Unlocked`, `Pin Setup`, `Unlock All`) behind a secondary tab or toggle so first-time users aren't blocked by it.
  3. **Verify End-to-End Scene/World Switching:** Ensure tapping any scene card visibly switches the actual Stage, Lighting, Event, and Finale (never staying stuck in the same bright indoor room).
- **Why Next:** Unanimous 7/7 coalition across every age and role—from a 7-year-old and a 58-year-old grandparent to a QA lead and a physics tinkerer. A blank front door makes Playhouse look unfinished in the first 10 seconds and hides the 9 chassis, 6 track styles, 5 events, and 4 finales already built underneath.
- **Strongest Objection & Guardrail:** *Kenji* and *Devon* warned that picture cards break trust immediately if clicking "Golden Sunset" or "Over Sea" still loads flat indoor daylight or identical physics reskins. **Guardrail:** Every curated card must deliver verified, visibly and mechanically distinct worlds, lighting, and rules—never cosmetic re-labels.
- **Who Wins / Who Pays:** **Wins:** Everyone (Leo, Tom, Marta, Priya, Claire, Kenji, Devon). **Pays:** Minor authoring/QA discipline to maintain accurate thumbnails and verified built-in scene contracts on schema bumps.

### 2. Eliminate Dead Solo-Driving Stretches via Pack Pacing, Auto-Director Camera & Clear Finale Payoffs
- **Tag & Backing:** `[FIX]` · `[DEALBREAKER]` · **8 pts (6/7 voters)** — `P-CLAIRE-2` (5), `P-LEO-2` (3)
- **Concrete Request:**
  1. **Root Physics & Pack Pacing:** Audit and fix why cars drop out of frame or hug rails solo after hazards (as seen in `race_clip.mp4`: after the pink car clips the pendulum at `00:02`, the white police cruiser drives completely alone along the left rail for 6 full seconds from `00:03`–`00:08`).
  2. **Smart Auto-Director Camera (Default in Competitive Events):** Dynamically track the tightest pack cluster, overtakes, and hazard impacts instead of locking a static chase camera onto an isolated car.
  3. **Explicit Catch-Up Rule Toggle:** Add drafting / pack catch-up strictly as an **explicit, visible Event rule toggle** (enabled in party/arcade pack-race presets, off in pure-physics presets).
  4. **Clear Finale Payoffs:** Give every sprint/circuit race a crisp, unmistakable payoff sequence (Water Splash, Collector Shelf slot-in, or Photoshoot podium beat) so runs resolve instead of trailing off.
- **Why Next:** Curated cards only get someone to click once. As *Claire* and *Leo* converged from opposite ends of the room, watching one car drive alone for 5+ seconds turns Playhouse into a 5-minute tech demo.
- **Strongest Objection & Guardrail:** Two sharp constraints emerged in debate:
  - *Devon:* Hidden rubber-banding destroys sandbox physics trust (`Free Physics`, `oil_slick` timing, rail friction become fake theater). **Guardrail:** Fix actual rail-drag/momentum stalls first; never hide silent catch-up inside default physics—expose it transparently as an Event rule.
  - *Kenji:* Jarring crash-cuts and loud arcade banners ruin ambient calm. **Guardrail:** Restrict rapid Auto-Director cuts and celebratory finale callouts to Race/Party events; keep Endless/Calm/Bedtime presets on smooth, uninterrupted camera sweeps.
- **Who Wins / Who Pays:** **Wins:** Claire, Leo, Priya, Marta, Tom, Devon (cleaner momentum). **Pays:** Camera/director state complexity; requires separating "Action Director" vs. "Calm Glide" camera behaviors cleanly.

### 3. Fix World/Time-of-Day Rendering Parity, Specular Track Glare & Warm Lighting Restraint
- **Tag & Backing:** `[FIX]` · `[DEALBREAKER]` · **6 pts (5/7 voters)** — `P-KENJI-1` (6) *(highest standalone pitch)*
- **Concrete Request:**
  1. **True World & Sky/Water Parity:** Ensure switching to `over-sea`, `Golden Sunset`, or `Night Lightbar Glow` visibly renders open ocean water, warm sunset sky/directional light, or moody night illumination—never falling back to flat indoor noon (`07_scene_sunset_stunts.png`).
  2. **Clamp Track Specular Blowout:** Fix the harsh white specular washout across orange plastic track crests (`race_clip.mp4` at `00:03`) by tuning roughness/clearcoat/tonemap response in the track material and environment lighting.
  3. **Warm Indoor Material Restraint:** Soften the overly sterile white/grey walls and ceiling in `Kid's Bedroom` (`01`, `08`) with warmer bounced fill and gentler contrast so living-room viewing stays comfortable over long sessions.
- **Why Next:** Visual craft is the foundation every other pitch rests on. When a "Sunset" or evening look renders flat white daylight and crests flash blinding white, ambient viewers (*Kenji*), parents (*Marta*), kids (*Leo*), and skeptics (*Devon*, *Claire*) immediately lose trust that Look Themes or Worlds actually work.
- **Strongest Objection & Guardrail:** *Leo* and *Priya* argued that warmer walls won't retain players if the front door is blank or races feel lifeless, and warned against making toy cars look muddy or dulling siren glow. **Guardrail:** Ship in tandem with #1 so scene cards immediately look true-to-label; clamp specular glare and warm room surfaces while preserving saturated toy paint and punchy emergency lightbars in Night modes.
- **Who Wins / Who Pays:** **Wins:** Kenji, Marta, Leo, Devon, Claire (and upgrades every screenshot/video capture). **Pays:** Shader/material tuning pass across `ToyPlasticTrackProvider`, Look Themes, and both Stages.

### 4. Simplify the Play HUD & Settings into a 10-Foot TV-Remote Mode (Plain English, Bold Focus, Zero Error Jargon)
- **Tag & Backing:** `[SIMPLIFY]` · `[DEALBREAKER]` · **5 pts direct (4/7 voters)** + shared HUD-declutter overlap from `P-MARTA-2` (1 pt) — `P-TOM-2` (5)
- **Concrete Request:**
  1. **Trim the 8-Button Bottom Dock to 4 Big Living-Room Controls:** Replace `Pick & Play`, disabled `Prev`, `Pause`, `Next`, `Replay`, `Cam: Chase`, `1.0x`, `Drive: Simple` (`01_play_hud_day.png`) with 4 large, plain-English buttons (`Shows`, `Pause`, `Next`, `Camera`), tucking speed/replay/manual-drive behind an expandable secondary trigger or quick menu.
  2. **10-Foot TV Legibility & Guaranteed Back-to-Cars:** Enlarge top-left status badges (`Kid's Bedroom`, `4 Cars`, `Day`), add unmistakable high-contrast D-pad focus scale/outline, and guarantee that pressing `Back` from any overlay cleanly returns to watching cars.
  3. **Purge Scary Tech Copy & Unconfigured Clutter:** Hide `Local Mode (Remote Unconfigured)` and `App Version: v1.0.0 · Check failed` (`06_settings_pairing.png`) from default surfaces, and stop pinning the `Remote • Y4B-ZKJ` pill over the 3D view when remote pairing is inactive/unconfigured.
  4. **Keep `Design Studio` Safely Gated:** Maintain the Settings toggle so casual users never stumble into 7 accordions of sliders from `Pick & Play`; optionally expose a quiet desktop keyboard shortcut for power users.
- **Why Next:** First-time living-room users (*Tom*) and busy parents (*Marta*) bounce inside 60 seconds when confronted with 13 on-screen HUD widgets, tiny labels, ambiguous focus, and failure strings that make the app look broken.
- **Strongest Objection & Guardrail:** *Priya* opposed hiding QR pairing too deeply (party guests need fast scan access), and *Devon* pushed for faster Studio entry than digging through Settings. **Guardrail:** Keep one clean, discoverable pairing icon inside Settings/Shows once remote pairing actually works (#5), and give desktop tinkerers a non-intrusive hotkey without adding a Studio button to `Pick & Play`.
- **Who Wins / Who Pays:** **Wins:** Tom, Marta, Kenji, Claire, Leo. **Pays:** Manual-drive (`Drive: Simple`) and `1.0x` speed toggles move one click deeper; desktop power users rely on Settings toggle or hotkey.

### 5. Fix Zero-Config Phone Remote Pairing & Layer Opt-In Couch Stakes (Car Claiming + Winner Banner)
- **Tag & Backing:** `[FIX / ADD]` · `[DEALBREAKER → DELIGHTER]` · **4 pts (3/7 voters)** — `P-PRIYA-2` (2), `P-PRIYA-1` (1), `P-MARTA-2` (1)
- **Concrete Request:**
  1. **Fix First — Zero-Config Phone Remote (`FIX`):** Resolve the `Local Mode (Remote Unconfigured)` dead end (`06_settings_pairing.png`) so scanning the displayed QR code works reliably out of the box—and never render a broken QR code or room code pill when signaling isn't reachable. Include instant parent/host actions on the phone (`Pause`, `Mute/Sirens`, `Next`, `Last Round`).
  2. **Layer Second — Opt-In Couch Stakes (`ADD`):** Inside competitive Race/Party events, let players on **either TV D-pad or paired phones** pick/claim a car (plus 1 playful boost/hazard trigger per run) culminating in a bold Winner Banner.
- **Why Next:** A visible QR code that says *"Remote Unconfigured"* immediately breaks credibility for both kitchen-bound parents (*Marta*) and social hosts (*Priya*). Once pairing works reliably and #1–#2 make races exciting on their own, lightweight car-claiming converts passive viewing into repeatable household/party replayability.
- **Strongest Objection & Guardrail:** *Kenji* would quit within minutes if loud banners and hazard spam hit calm sessions; *Tom* refused mandatory phones to play with grandkids; *Marta* rejected multi-phone setup friction on weeknights. **Guardrail:** Phones remain **100% optional** (TV D-pad alone can claim a car or watch passively); Couch Stakes, hazard triggers, and Winner Banners are strictly scoped to Race/Party modes—never Chill/Endless/Bedtime.
- **Who Wins / Who Pays:** **Wins:** Priya, Leo, Marta (working kitchen remote). **Pays:** Signaling/LAN reliability engineering plus clean mode-gating so party mechanics never leak into calm presets.

---

## Strongest Unresolved Tensions

1. **Tinkerer Depth vs. Zero-Landmine Living Room**
   - *Devon* wants one-click access to `Design Studio`, mechanically extreme stress-test scenes, and telemetry to verify real physics depth. *Leo, Marta, Tom, Priya, and Claire* unanimously rejected placing `Design Studio` inside `Pick & Play` as an accidental-click "homework landmine" / "social grenade."
   - **Operating Line:** Keep `Design Studio` gated in Settings (+ optional desktop keyboard hotkey), never inside `Pick & Play`, and satisfy tinkerers inside the front door by making built-in scenes span genuine physics/track extremes.
2. **Pack Drama Rubber-Banding vs. Physics Honesty**
   - *Claire, Leo, and Priya* need tight packs so races stay dramatic past second 2; *Devon* drew a hard line against hidden catch-up invalidating `Free Physics`, `oil_slick` hazards, and rail tuning.
   - **Operating Line:** Fix real rail-stall/momentum loss and deploy a Pack Auto-Director camera first; expose catch-up/drafting solely as an explicit, labeled Event rule toggle.
3. **Social Party Energy vs. Calm Ambient Sanctuary**
   - *Priya* and *Leo* crave loud sirens, car-claiming, cheeky boost/hazard taps, dynamic crash cuts, and big Winner Banners; *Kenji* and *Marta* need warm, glare-free, siren-free, uninterrupted flow for evenings and bedtime.
   - **Operating Line:** Treat **Party/Race** and **Calm/Ambient** as hard-separated lanes across lighting, audio, camera cuts, and banners—never average them into a lukewarm compromise that disappoints both sides.

---

## What Keeps People Hooked (Protect These)

- **Instant Live 3D Simulation on Launch:** Booting straight into moving toy cars on an orange track (`01_play_hud_day.png`)—with zero login wall, splash wizard, or setup screen—hooked every persona within 2 seconds. Never gate launch behind a menu.
- **Tactile Toy-Box Silhouette & Track Craft:** Chunky die-cast vehicle proportions, oversized wheels, translucent orange plastic rails, blue clip connectors, roadside sweepers, and collision/wheel sparks (`01`, `08`, `race_clip.mp4`) create unmistakable miniature charm.
- **Design Studio Hidden by Default:** Keeping the 7-accordion `Design Studio` drawer gated in Settings (`05_design_studio.png`) was explicitly credited by parents and grandparents as the guardrail preventing kids from accidentally breaking the sim.
- **Deep Underlying Toybox Breadth:** 9 distinct chassis, 7 car packs, 6 track styles, 5 events, 4 finales, 5 physics profiles, and 3 sound packs already exist in-engine—the opportunity is exposing and verifying them reliably, not starting over.
- **Zero-Download Browser Remote Architecture:** The thin `/?remote=CODE` phone web remote (zero Godot WASM download) is the right architectural bet for living-room households—it just needs reliable out-of-the-box connectivity.

---

## Post-Vote Roadmap Cross-Check (`PLAN-REGISTRY.md`)

| Priority | Roadmap Status | Registry Citation(s) | Concrete Gap / Action Needed |
|---|---|---|---|
| **#1 Curated Built-In Scenes as One-Tap Picture Cards (Fix Blank `Scenes` Front Door)** | **Partially Covered** *(Intentional Shift / UX Gap)* | `5-Pillar Track Architecture` (Phase 1 Wave 1.2 `Scene Loader`, Phase 4 Wave 4.2 `ToyboxDeck & Art Badges`, Phase 5 Wave 5.2 `Visual Verification` — `started`); `Kid's Bedroom Stage` (Phase 4 Wave 4.1–4.2 — `done`) | Moving to `Live Mix` with 0 built-in scenes left `Pick & Play` → `Scenes` blank behind 9 filter chips, which 7/7 personas rejected immediately. Re-introduce curated one-tap visual cards (including a Quiet/Bedtime preset) or stop landing `Pick & Play` on an empty `Scenes` tab. |
| **#2 Pack Pacing, Auto-Director Camera, Explicit Catch-Up & Clear Finale Payoffs** | **New Blind Spot** | Narrow overlap only: `5-Pillar Track Architecture` (Phase 2 Wave 2.2 `Meter-Scaled Car Physics, Collisions, AI & Finales` — `finished`); `Kid's Bedroom Stage` (Phase 2 Wave 2.2 `Enclosed Finale Camera Clamping` — `finished`) | No plan addresses 5-second solo-driving dead air, rail-stall momentum recovery, a pack-tracking Auto-Director camera, an explicit catch-up Event rule toggle, or celebratory finale payoffs. Needs a fresh `/draft`. |
| **#3 Warm Lighting, Specular Track Glare & True World/Time-of-Day Rendering** | **Partially Covered** | `Kid's Bedroom Stage` (Phase 3 Wave 3.2 `Window Lighting & Light Shafts` — `done`); `5-Pillar Track Architecture` (Phase 3 Wave 3.2 `ToyPlasticTrackProvider` — `finished`, Phase 5 Wave 5.2 `Visual Verification` — `started`) | Bedroom lighting and plastic track rendering are marked done, yet live captures show harsh white specular track glare (`race_clip.mp4` `00:03`) and sterile indoor walls. Needs a targeted lighting/material tuning pass (plus ensuring `capture_persona_snapshot.gd` sets explicit stages/lighting directly when built-in scenes are absent). |
| **#4 10-Foot TV-Remote Mode, Cleaner HUD & Suppressing Error Jargon** | **Partially Covered** | `Design Studio Simplification` (Phase 1 Wave 1.2 `HUD, Pick & Play, and Shell Gating` — `done`); `5-Pillar Track Architecture` (Phase 4 Wave 4.2–4.3 `Host UI / Settings` — `finished`) | `Design Studio` gating is done and validated by the panel. However, **no** plan covers trimming the 8-button Play HUD to 4 plain-English 10-foot controls, bold TV focus states, guaranteed `Back`-to-cars, or hiding `Check failed` / `Remote Unconfigured` clutter. Needs a dedicated HUD/TV-ergonomics `/draft`. |
| **#5 Zero-Config Phone Remote Pairing & Opt-In Couch Stakes** | **New Blind Spot** | Minor schema wiring only: `5-Pillar Track Architecture` (Phase 4 Wave 4.3 `Phone Remote` — `finished`) | Wave 4.3 only synced v6 track fields to the Phone Remote. Nothing in `PLAN-REGISTRY.md` fixes out-of-the-box `Local Mode (Remote Unconfigured)` QR pairing, adds quick household controls (`Mute/Siren`, `Last Round`), or scopes opt-in Couch Stakes (car claiming + Winner Banners). Needs a fresh `/draft`. |

---

## Vote Tally Appendix

*35 verified points across 7 valid ballots (5 points per persona, max 2 self-points).*

| Pitch ID | Author | Points | Voters |
|---|---|---:|---|
| `P-KENJI-1` | Kenji | **6** | Kenji (2), Leo (1), Devon (1), Claire (1), Marta (1) |
| `P-LEO-1` | Leo | **5** | Leo (2), Priya (1), Claire (1), Tom (1) |
| `P-CLAIRE-2` | Claire | **5** | Claire (2), Priya (2), Leo (1) |
| `P-TOM-2` | Tom | **5** | Tom (2), Kenji (1), Claire (1), Marta (1) |
| `P-MARTA-1` | Marta | **4** | Kenji (2), Marta (1), Tom (1) |
| `P-LEO-2` | Leo | **3** | Devon (1), Marta (1), Tom (1) |
| `P-DEVON-1` | Devon | **2** | Devon (2) |
| `P-PRIYA-2` | Priya | **2** | Priya (1), Leo (1) |
| `P-PRIYA-1` | Priya | **1** | Priya (1) |
| `P-MARTA-2` | Marta | **1** | Marta (1) |
| `P-CLAIRE-1` | Claire | **1** | Devon (1) |
| `P-DEVON-2` | Devon | **0** | — |
| `P-KENJI-2` | Kenji | **0** | — |
| `P-TOM-1` | Tom | **0** | — |
