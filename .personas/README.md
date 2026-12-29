# `.personas/` — Synthetic User Panel

Repeatable multi-persona critique, debate, and Top-5 prioritization workspace.

## Core Design Principles

1. **Zero game coupling in `roster/`:** Every persona file describes a *real human* — life context, household, devices, patience, competing habits, joy triggers, pet peeves, and argument style. **Never** reference Playhouse, tracks, cars, stages, presets, remotes, or specific game features inside `roster/*.md`.
2. **Non-binding relationship to the product:** Personas do not permanently belong to "active user" or "tester". Each panel run assigns a **session lens** per persona (e.g., `active-weekly`, `first-time-tester`, `lapsed-user`) so the same roster can be re-run across milestones and roles.
3. **Blind to the roadmap:** During Stage 0 (snapshot) and Stages 1–2 (critique & debate), personas only see the factual **current state** of the product (`game-snapshot.md` + captured visuals). `.planning/` and `authoring.postponedBacklog` are strictly excluded until Stage 3's post-vote Moderator check.
4. **Automated, neutral snapshot:** Every run builds its own fresh snapshot directly from live contracts, UI surfaces, and headless captures (`node scripts/persona-snapshot.mjs`) — no manual cherry-picking.

## Directory Layout & Git Tracking

| Path | Tracked in Git? | Purpose |
|---|---|---|
| `.personas/README.md` | Yes | Rules, authoring template, and usage guide |
| `.personas/roster/*.md` | Yes | Pure, game-agnostic human personas (6–8 recommended) |
| `.personas/reports/*.md` | Yes | Final timestamped Top-5 Moderator deliverables (`YYYY-MM-DD[-slug]-top5.md`) |
| `.personas/sessions/` | **No (gitignored)** | Ephemeral per-run working files: `game-snapshot.md`, `visual-walkthrough.md`, `media/` screenshots & race clip, blind `solo/` critiques, `debate.md`. Clean up manually whenever you like. |

## Running a Panel

### Inside Antigravity
Invoke the `persona-panel` skill (see `.agents/skills/persona-panel/SKILL.md`), for example:
- *"Run a persona panel baseline"*
- *"Run the persona panel with Leo and Marta as active users, Claire and Tom as first-time testers"*
- *"Run a fast/text-only persona panel"*

### Generating the Automated Snapshot (Local Docker or Cloud / Google AI Studio)

```bash
# Auto-detects Docker (playhouse-godot-android) -> Cloud Xvfb wrapper (/tmp/localroot/xvfb-godot.sh) -> native godot -> text-only fallback
node scripts/persona-snapshot.mjs --slug baseline

# Cloud sandbox (e.g., Google AI Studio) — auto-bootstrap Xvfb + Mesa OpenGL3 + Godot 4.4.1 if missing
node scripts/persona-snapshot.mjs --slug cloud-run --setup-cloud

# Fast text-only snapshot (skips 3D screenshots & race clip)
node scripts/persona-snapshot.mjs --slug quick --no-media
```

## Authoring or Adding a Persona

Create a new file under `.personas/roster/NN-firstname.md` with these sections:
1. **Snapshot** (age, living situation, typical free-time windows)
2. **Devices & Tech Comfort** (screens, remotes/controllers, app-install tolerance, jargon tolerance)
3. **Attention, Patience & Friction Limits** (how fast they quit, clutter sensitivity, audio/visual fatigue)
4. **Current Play & Media Diet** (what actually wins their time slot today and *why*)
5. **Core Motivations & Joy Triggers** (what reliably delights them)
6. **Pet Peeves & Dealbreakers** (what makes them close an app and never return)
7. **Voice & Debate Style** (how they talk, argue, push back, and compromise in a room)

**Sanity check before saving:** Search your new persona file for any game-specific nouns. If the persona would make just as much sense evaluating a completely different living-room app or toy, it is clean.
