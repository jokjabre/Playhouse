---
name: capture
description: >-
  Use when the user says "capture this", "capture that",
  "save knowledge", "save learnings", or "remember this",
  or runs /capture. Reviews the current session for durable,
  reusable project knowledge and proposes concise additions to
  AGENTS.md, nested AGENTS.md, or .instructions reference files.
  Presents candidates and waits for user approval before editing.
---

# Capture Session Knowledge

Review the current session for the highest-value reusable knowledge
learned here. Propose candidates first; write nothing until the user
approves.

## 1. Scan the Session

Look for:

- Wrong turns that cost time or tokens
- Non-obvious project invariants discovered late
- Commands, flags, or environment quirks that ended investigation
- Pitfalls that caused silent failures or misleading results

Ignore:

- Ephemeral task state, current bug details, temporary workarounds
- Facts already in `AGENTS.md`, `.instructions/`, or `docs/`
- Facts obvious from reading the nearby code
- Investigation narration, command logs, or line numbers likely to change

Aim for 0–3 strong candidates. Zero is valid; say so and stop.

## 2. Dedupe Against Existing Instructions

Read:

- Root `AGENTS.md`
- Relevant nested AGENTS files (e.g., `tv-godot/AGENTS.md`)
- Relevant `.instructions/*.md` files

For each candidate:

- Already covered → drop it
- Overlaps an existing rule → propose an edit/merge
- Contradicts an existing rule → flag it for replacement

## 3. Present Candidates (No Writes Yet)

For each candidate, show:

```text
1. <Short rule/gotcha as it would be written>
   Destination: <file path or "new .instructions/<Topic>.md">
   Why it earns space: <time/tokens saved; what it prevents>
   Action: append / edit existing rule / replace stale rule
```

Keep rationale in the proposal only; it must not go into the file.
Wait for explicit approval (`capture 1, 3`, `capture all`, edits).
If the user declines or edits, do not write the unapproved version.

## 4. Route to the Right Destination

Prefer the least-read destination that matches the scope:

1. Root `AGENTS.md` — almost never. Use only for repo-universal rules
   needed on virtually every task.
2. Subtree `AGENTS.md` (e.g., `tv-godot/AGENTS.md`) — rules that apply
   to every edit inside that subtree.
3. Existing skill under `.agents/skills/<id>/SKILL.md` —
   for workflow/procedure-shaped knowledge.
4. Existing `.instructions/<Topic>.md` — default for conditional
   or task-specific rules, pitfalls, and references. Append or merge.
5. New `.instructions/<Topic>.md` — only if no existing topic fits.
   Add a matching trigger line to root `AGENTS.md`.
6. `docs/` — for human-facing reference material, not agent behavior
   rules. Flag separately instead of putting it in `.instructions/`.

If creating a new `.instructions` file:

- Match existing naming and formatting conventions
- Add a trigger line under `## Conditional Instructions` in `AGENTS.md`
- Use repo-relative paths like `.instructions/<Topic>.md`
- Verify the referenced path exists after creation

If a target `.instructions/*.md` file (such as
`.instructions/Knowledgebase.md`) reaches ~15–20 KB or mixes
distinct trigger domains:

- Propose splitting it into focused `.instructions/<Topic>.md` files
  as part of the candidate proposal (wait for approval before moving
  content).
- After splitting, update affected triggers/links in `AGENTS.md`,
  `tv-godot/AGENTS.md`, and cross-referencing `.instructions/*.md`
  files, then run `node scripts/check-parity.mjs`.

## 5. Apply Approved Changes

- State rules as direct instructions or gotchas with concrete
  file/symbol/command anchors.
- No investigation story, dates, or volatile line numbers.
- Match existing formatting: short lines, compact bullets, short tables.
- Prefer editing an existing bullet over adding a near-duplicate.
- If a new file is created, verify its trigger link in `AGENTS.md`.
- Do not run code tests for documentation-only edits.
- Report back with files changed, exact bullets added/edited,
  and any new trigger added.
