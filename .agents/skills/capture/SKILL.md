---
name: capture
description: >-
  Playhouse successor to /learn. Use when the user runs /capture or /learn,
  says "capture this", "capture that", "save knowledge", "save learnings",
  "remember this", or after a correction or non-obvious setup worth
  persisting. Reviews the session for durable, top-level project knowledge
  and reusable workflow rules, strips volatile pre-production numbers/values,
  proposes concise candidates (including pruning stale ones), and waits for
  explicit user approval before editing.
---

# Capture (Playhouse Successor to `/learn`)

Single workflow for persisting durable learnings from a session — covering
both **project knowledge** (`AGENTS.md`, `.instructions/`) and **reusable
workflow/behavior corrections** (`.agents/skills/`). Propose first; write
nothing until the user approves.

## 1. Pre-Production Knowledge Standard (Top-Level Only)

Playhouse is in active pre-production and systems are still mutable.
Concrete facts hardcoded into instructions go stale fast and hurt big
refactors/overhauls.

**Keep only:**

- Top-level **ideas, design intent, and reasoning** (the *why*)
- Architectural **invariants and cross-system coupling** (what must stay
  in lockstep)
- Non-obvious **gotchas, failure modes, and environment quirks**
- Reusable **user corrections or workflow preferences** (when acting as
  `/learn`)

**Strip and avoid:**

- Exact numbers, dimensions, counts, budgets, timings, cache caps, pixel
  sizes, UV/shader packing math, enum indices, or threshold literals
- Values duplicated from code, JSON contracts, or schemas — **reference
  the canonical file/symbol instead** (e.g., `scene-catalog.json`,
  `CarMeshBuilder`)
- Volatile line numbers, dates, investigation narration, command logs,
  ephemeral task state, or facts obvious from reading nearby code

**Rule of thumb:** *If an entry has no meaning left after stripping
concrete values, drop it.*

## 2. Scan the Session

Look for 0–3 high-value candidates across:

- **Corrections & preferences** — mistakes the user corrected or rules
  they asked you to follow going forward
- **Non-obvious invariants & gotchas** — wrong turns, silent failures,
  misleading results, or environment quirks discovered late
- **Stale / over-concrete existing rules** — instructions contradicted by
  this session or weighed down by numbers that belong in code

Zero is valid; say so and stop.

## 3. Dedupe & Audit Against Existing Instructions

Read:

- Root `AGENTS.md`
- Relevant subtree `AGENTS.md` (e.g., `tv-godot/AGENTS.md`)
- Relevant `.instructions/*.md` files
- Relevant `.agents/skills/<id>/SKILL.md` files (for workflow/behavior
  learnings)

For each candidate:

- Already covered → drop it
- Overlaps an existing rule → propose merging/tightening
- Contradicts an existing rule or contains stale concrete values →
  propose replacing or removing it

## 4. Present Candidates (Interactive Approval, No Writes Yet)

For each candidate, show:

```text
1. <Top-level rule/idea as it would be written — no volatile numbers>
   Destination: <file path or "new .instructions/<Topic>.md">
   Why it earns space: <what it prevents or preserves>
   Action: append / merge / replace stale / remove stale
```

Keep rationale in the proposal only; do not write it into the target file.

Offer an easy `/learn`-style approval flow:

- When there are discrete candidates, use `ask_question` (multi-select
  when 2+) or accept a quick reply (`all`, `1, 3`, edits, or `skip`).
- Wait for explicit approval before making any edit.
- If the user declines or edits a candidate, never write the unapproved
  version.

## 5. Route to the Right Destination

Prefer the least-read destination that matches the scope:

1. **Root `AGENTS.md`** — almost never; only repo-universal rules needed
   on virtually every task.
2. **Subtree `AGENTS.md`** (e.g., `tv-godot/AGENTS.md`) — rules that
   apply to every edit inside that subtree.
3. **Existing skill under `.agents/skills/<id>/SKILL.md`** —
   workflow, procedure, or `/learn`-style behavior rules.
4. **Existing `.instructions/<Topic>.md`** — default for conditional
   architecture rules, invariants, reasoning, and gotchas. Prefer
   merging/editing over appending.
5. **New `.instructions/<Topic>.md`** — only if no existing topic fits;
   add a matching trigger line under `## Conditional Instructions` in
   root `AGENTS.md`.
6. **`docs/`** — human-facing reference only, not agent behavior rules.
   Flag separately instead of putting it in `.instructions/`.

If a target `.instructions/*.md` file grows large or mixes distinct
trigger domains, propose splitting it (wait for approval before moving
content). After any split or new file, update trigger links in
`AGENTS.md`, `tv-godot/AGENTS.md`, and cross-referencing `.instructions/`
files, then run `node scripts/check-parity.mjs`.

## 6. Apply Approved Changes

- Write crisp, direct rules focused on **reasoning and invariants** with
  file/symbol anchors instead of copied values.
- Match existing formatting: short lines, compact bullets, short tables.
- Prefer editing/tightening an existing bullet over adding a duplicate.
- Verify any new `.instructions/` trigger link in `AGENTS.md` and run
  `node scripts/check-parity.mjs` if any instruction paths changed.
- Do not run code tests for documentation-only edits.
- Report back concisely with files changed and what was added, merged,
  or removed.
