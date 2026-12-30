---
name: persona-panel
description: >-
  Run a repeatable multi-persona product critique, structured room debate, and
  Top-5 prioritization panel for Playhouse using the game-agnostic roster in
  .personas/roster/. Automates a roadmap-blind factual game snapshot (with
  optional headless Godot screenshots and race video across Docker or cloud
  sandboxes like Google AI Studio), runs isolated parallel persona subagents,
  facilitates a 2-round debate + constrained vote, and saves the final
  timestamped Top-5 report to .personas/reports/.
---

# Persona Panel (Automated Critique, Room Debate & Top-5 Synthesis)

Orchestrates a 4-stage synthetic user panel using `invoke_subagent` +
`send_message` for isolated persona memory, parallel fan-out, and exact Gemini
model control.

## Hard Rules

1. **Never use Gemini Carbon** on any stage or subagent. Stick to **Gemini
   Helium** (`High`/`Medium`) and **Gemini Neon** (`Medium`/`High`) — or
   **Gemini Hydrogen** only if Helium is unavailable.
2. **Strict roadmap blindness during Stages 0–2:** Personas and the Visual
   Observer MUST NOT read `.planning/`, `PLAN-REGISTRY.md`, or
   `scene-catalog.json`'s `authoring.postponedBacklog`. Only the Stage 3
   Moderator reads `.planning/PLAN-REGISTRY.md`, *after* all votes are cast.
3. **Strict persona isolation in Stage 1:** Spawn each persona as its own
   separate `invoke_subagent` call in parallel. Never simulate multiple personas
   in one prompt.
4. **Keep `.personas/roster/` game-agnostic:** Never edit persona files to add
   Playhouse-specific references. Assign relationships (`active` vs
   `first-time-tester` vs `lapsed`) strictly in the run-time prompt.
5. **Git hygiene:** Write all ephemeral working files under
   `.personas/sessions/<session-id>/` (gitignored). Write ONLY the final
   deliverable to `.personas/reports/<YYYY-MM-DD>-<slug>-top5.md` (tracked).

---

## Model & Cost Policy (Zero Carbon)

| Stage / Role | Default Model | Notes |
|---|---|---|
| Stage 0 — Snapshot script | Coordinator (`run_command`) | Zero LLM tokens (`scripts/persona-snapshot.mjs`) |
| Stage 0b — Visual Observer (1 agent, if media exists) | `Gemini Neon (Medium)` | Watches screenshots + race clip **once** so personas don't pay 7× video tokens |
| Stage 1 & 2 — Personas (parallel `research` subagents) | **Balanced default:** `Gemini Neon (Medium)` for `first-time-tester` / craft-skeptic personas (`02-marta`, `06-claire`, `07-tom`); `Gemini Helium (High)` for the remaining personas.<br>• **Fast mode** (if user asks): all `Gemini Helium (High)`<br>• **Deep mode** (if user asks): all `Gemini Neon (Medium)` | Reuse the **same** subagent `conversationId` via `send_message` across Round A and Round B so each persona retains its private memory |
| Stage 3 — Moderator (1 `research` subagent) | `Gemini Neon (High)` | Single call; synthesizes Top 5, tensions, and post-vote `PLAN-REGISTRY.md` diff |

---

## Stage 0 — Automated Factual Snapshot

Run the automated snapshot generator first:

```bash
# Local Docker, native display / xvfb-run, or pre-configured cloud sandbox (auto-detects via scripts/detect-env.sh)
node scripts/persona-snapshot.mjs --slug <slug>

# Explicitly pick a backend when needed
# --backend auto|docker|native-xvfb|native-display|cloud|none

# Debian cloud sandbox like Google AI Studio (bootstraps Xvfb + Mesa OpenGL3 + Godot 4.4.1 if needed)
node scripts/persona-snapshot.mjs --slug <slug> --setup-cloud

# Fast text-only run (when user asks for quick/no-media)
node scripts/persona-snapshot.mjs --slug <slug> --no-media
```

Read the JSON manifest printed to stdout (also saved at
`.personas/sessions/<session-id>/manifest.json`). Note the exact paths:
- `snapshotPath` (`game-snapshot.md`)
- `visualWalkthroughPath` (`visual-walkthrough.md`)
- `soloDir`, `debatePath`, `reportPath`
- `roster` (all `.personas/roster/*.md` files)
- `media.screenshots`, `media.raceVideo`, `media.raceKeyframes`

### Stage 0b — Single Visual Observer (Only if `captureOk === true`)

Spawn **1** `research` subagent (`Model: "Gemini Neon (Medium)"`,
`Role: "Visual Snapshot Observer"`):
- Instruct it to read all PNGs in `media.screenshots` (`MediaResolution: "medium"`)
  and `media.raceVideo` (`FPS: 1`, `MediaResolution: "medium"`, `ContentLayers: ["frames"]`)
  — or `media.raceKeyframes` if `ffmpeg` was unavailable.
- Output a **strictly neutral, factual visual log (<= 600 words)** covering:
  1. Default landing screen & Play HUD (controls visible, icon/label clarity, couch legibility, clutter).
  2. Toybox Deck, Design Studio & Settings/Pairing screens (density, terminology exposed, visual hierarchy, TV-remote friendliness).
  3. 3D visual craft across scenes (lighting, materials, contrast, camera framing, environmental detail).
  4. Race clip motion & pacing (action rhythm, camera cuts, readability of cars/hazards, start-to-mid flow, any visual glitches).
- **No recommendations or opinions** — pure observation only.
- Save the observer's output to `visualWalkthroughPath`.

---

## Stage 1 — Blind Solo Critiques (Parallel Subagents)

Assign non-binding **Session Lenses** before launching (unless the user
specified custom assignments, rotate or use this balanced default):
- **Active Weekly Users (using it for ~6–8 weeks):** `01-leo`, `02-marta`, `03-devon`, `05-kenji`
- **First-Time Evaluators / Testers (trying it for the first time today):** `04-priya`, `06-claire`, `07-tom`

Launch **one `invoke_subagent` per persona in a single parallel batch**
(`TypeName: "research"`, distinct `Role` like `"Persona: Leo (Active)"`, exact
`Model` per policy above). Record every returned `conversationId`.

Each persona prompt MUST include:
1. Their exact persona file path (`.personas/roster/<file>.md`) to read first.
2. Their assigned **Session Lens** (`Active Weekly User` vs `First-Time Tester`)
   and explicit reminder to stay 100% true to their persona's life, hardware,
   patience, competing habits, and voice.
3. Exact paths to read: `snapshotPath` and (if generated) `visualWalkthroughPath`,
   plus at most **3 key screenshots** (`01_play_hud_day.png`,
   `02_deck_scenes.png`, `06_settings_pairing.png` at `MediaResolution: "low"`)
   so visual impressions are grounded without wasting tokens.
4. **Strict blindness rule:** *"Do NOT inspect any other files in the repository,
   do NOT read `.planning/`, and do NOT read other personas' files."*
5. **Required concise format (strict cap: <= 450 words total):**
   - **First-60-Seconds / Bounce Trigger:** Exact moment you'd close it (or what almost made you quit on Day 1).
   - **What Keeps Me Hooked (and Why):** Concrete aspects that genuinely work for you.
   - **Current Choices I Dislike & Want Changed:** Specific real things from the snapshot/visuals.
   - **What I Would Remove, Hide, or Simplify:** At least one concrete cut/simplification.
   - **Second-Session ("Tuesday Night") Test:** What brings you back next week—or why you wouldn't return.
   - **My Top 2 Pitches** — labeled `P-<NAME>-1` (your #1 priority) and `P-<NAME>-2`:
     - Tag each: `[FIX | REMOVE | SIMPLIFY | ADD]` and `[DEALBREAKER | DELIGHTER]`
     - 2–3 concrete sentences explaining *what* should change and *why it matters to your real life/session*.

When all persona subagents reply:
- Save each full solo response to `<soloDir>/<persona-id>.md`.
- Build a compact **Room Pitch Digest** containing ONLY the Persona Name, Lens,
  and their 2 titled pitches (`P-<NAME>-1`, `P-<NAME>-2`) — keep the digest
  under ~2,200 words so Stage 2 stays sharp and token-efficient.

---

## Stage 2 — "The Room" (2 Debate Rounds + Constrained Vote)

Reuse the **exact same persona subagent `conversationId`s** via parallel
`send_message` calls!

### Round A — Challenge & Defend (Parallel `send_message`)
Send the **Room Pitch Digest** to every persona with these rules (**<= 220 words**):
1. **Defend your #1:** Argue concretely why your #1 pitch should be built *next*
   ahead of at least one named rival pitch.
2. **Call out a conflict:** Name at least one rival pitch that would actively
   **hurt, clutter, or alienate** your experience (and explain why).
3. **Optional ally:** Name at most one other persona's pitch that genuinely helps
   you too.
4. Stay ruthlessly in character — no corporate politeness, no vague "let's do
   everything!" compromises.

Collect all Round A replies into a compact Round A transcript.

### Round B — Rebuttal, Coalition & Constrained Vote (Parallel `send_message`)
Send the **Round A transcript** to every persona with these rules (**<= 200 words**):
1. **Rebuttal / Refinement (<= 110 words):** Answer pushback against your pitch.
   Either hold your ground with sharper reasoning, narrow scope to answer an
   objection, or merge into a coalition with another persona on a shared root fix.
2. **Constrained Vote (REQUIRED exact format):**
   Distribute **exactly 5 points** across Pitch IDs in the room:
   - **Maximum 2 points** may go to your own pitches combined (forces at least
     3 points to go to pitches from other personas!).
   - Format strictly as lines: `VOTE: <PITCH-ID> = <points> — <1-line reason>`

After all Round B replies arrive:
- Verify each persona's points sum to 5 (max 2 self-points), compute the exact
  total point table, and write the full Stage 2 record (Pitch Digest, Round A,
  Round B, and Point Tally) to `debatePath`.
- Clean up the persona subagents with `manage_subagents(Action="kill", ConversationIds=[...])`
  so no idle background persona agents linger.

---

## Stage 3 — Moderator Synthesis & Final Tracked Report

Spawn **1** `research` subagent (`Model: "Gemini Neon (High)"`,
`Role: "Product Panel Moderator"`) with a clean context containing:
- `snapshotPath` (`game-snapshot.md`)
- `debatePath` (Pitch Digest, Round A, Round B, and verified Vote Tally)
- `.planning/PLAN-REGISTRY.md` *(revealed ONLY here, post-vote!)*

Instruct the Moderator to synthesize and return the final Markdown report with
these exact sections:

1. **Session Summary** (date, commit, capture mode, active vs. evaluator split).
2. **Top 5 Ranked Requests** (ordered by vote strength + cross-persona impact +
   durability of argument; merge coalition pitches when they share one root fix):
   For each item #1–#5:
   - **Title & Tag:** `[FIX | REMOVE | SIMPLIFY | ADD]` · `[DEALBREAKER | DELIGHTER]` · Votes & Backers
   - **Concrete Request:** Specific, actionable description grounded in current Playhouse.
   - **Why Next:** The winning arguments from the room.
   - **Strongest Objection & Guardrail:** The sharpest pushback raised in the room and how to protect the dissenting persona(s) when building it.
   - **Who Wins / Who Pays:** Explicit trade-off ledger.
3. **Strongest Unresolved Tensions** (2–3 genuine design tensions the room could
   not cleanly resolve — e.g., power-user depth vs. zero-menu couch play).
4. **What Keeps People Hooked (Protect These)** (consensus strengths across
   active users & testers).
5. **Post-Vote Roadmap Cross-Check** (table mapping each Top-5 item against
   `.planning/PLAN-REGISTRY.md`: `Already Planned`, `Partially Covered`, or
   `New Blind Spot`).
6. **Full Vote Tally Appendix** (compact table of Pitch ID, Author, Points, Voters).

Save the Moderator's final report to `reportPath`
(`.personas/reports/<YYYY-MM-DD>-<slug>-top5.md`) and present a concise summary
with a clickable link to the report (noting that any winning item can go
straight into `/draft` to spec and plan).

---

## Cloud / Google AI Studio Portability

- In **Google AI Studio** or any no-Docker Debian sandbox, Stage 0 runs cleanly
  via `node scripts/persona-snapshot.mjs --slug <slug> --setup-cloud`, which
  uses `scripts/setup-cloud-env.sh` + `tv-godot/tests/capture_persona_snapshot.gd`
  (or `--no-media` if no graphics libs are needed).
- Because `.personas/roster/*.md` and `game-snapshot.md` are plain self-contained
  Markdown, the exact same 4-stage prompts can also be executed directly in a
  cloud Gemini script or Google AI Studio session outside Antigravity.
