---
name: draft
description: >-
  Shared drafting, review, and approval workflow for Playhouse work. Use when
  the user invokes /draft or wants to draft, spec, or plan a Playhouse content
  fragment (Stage, Track, Event, Finale, Toy Box item, or Scene) or a general
  engineering/UI/refactor plan before saving to .planning/ or writing code.
---

# Draft (Shared Lifecycle & Router)

Single entry point for drafting specs and plans with consistent questioning,
artifact review, explicit approval, and persistence to `.planning/`.

## 1. Pick Questioning Mode

Check whether the user already named a mode:

- **`deep`** (`/grill-me` style): Interview first before drafting. Probe
  goals, edge cases, constraints, trade-offs, and non-trivial defaults in
  focused rounds (use `ask_question` for discrete choices or short grouped
  questions). Do not silently assume non-trivial decisions.
- **`conversational`** (fast): Research the codebase/contracts, fill in
  sensible defaults, draft the artifact quickly, and ask only top-level
  questions for genuine ambiguities or major trade-offs.

If the user did **not** specify a mode, ask once upfront with `ask_question`
before drafting:
- `deep` — `/grill-me` style interview to flesh out details
- `conversational` — sensible defaults + top-level questions

## 2. Route by Intent (Not Keywords)

Read the matching companion reference file before drafting:

| What the user is drafting | Reference to read |
|---|---|
| Any Playhouse **content fragment** — Stage (location), Track (track type or track style), Event, Finale, Toy Box item (chassis, fleet pack, sound pack, physics profile, look theme, toy box kit), or Scene — **even when phrased as a plan** (e.g. "draft a plan for adding a new location") | `.agents/skills/draft/add-fragment.md` |
| Everything else — UI overhaul, refactor, tooling, architecture, bug-fix wave, or general multi-step engineering task | `.agents/skills/draft/planning.md` |

If the user asked for a **plan** for a content fragment, follow
`add-fragment.md` first (spec + approval + fragment doc), then hand off to
`planning.md` (Step 6 of `add-fragment.md`) to draft the implementation plan.

## 3. Universal Lifecycle (Draft → Agree → Save)

1. **Research first — do not write `.planning/` or edit code yet.**
   - Follow the routed reference's reading list and format rules.
   - Choose a kebab-case `{session-name}` for the folder under `.planning/`.
2. **Draft for review.**
   - In `deep` mode, run focused interview rounds until key details are
     settled, then produce the draft artifact.
   - In `conversational` mode, draft directly and list any open top-level
     questions.
   - Regardless of the mode, ALWAYS present the draft as a reviewable artifact
     with `UserFacing: true` and `RequestFeedback: true`.
   - **If Plan mode is active** (where `write_file` is blocked by the read-only
     pre-tool hook): pass the complete verbatim draft markdown through
     `exit_plan_mode` with a single-purpose hand-off instructing the execution
     turn **only** to:
     1. Write the draft artifact with `UserFacing: true` and
        `RequestFeedback: true`.
     2. Post only a brief pointer + any open questions (do not re-summarize the
        artifact, do not write `.planning/`, and do not edit workspace code).
   - If artifact creation fails for any other reason, you may fall back to
     pasting the draft inline in chat, but ALWAYS report the exact tool error
     to the user first.
3. **Wait for explicit user agreement.**
   - Iterate on the draft artifact if the user requests changes or answers
     questions.
4. **Save to `.planning/{session-name}/` only after approval.**
   - Write the outputs defined by the routed reference (`{kind}-{id}.md` for
     `add-fragment.md`; `plan.md`, `orchestrate.md`, and `PLAN-REGISTRY.md`
     for `planning.md`).
   - Do **not** start implementing code unless the user explicitly asks.
