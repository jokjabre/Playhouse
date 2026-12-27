# Planning Reference (Phase → Wave → Task)

Companion reference for `.agents/skills/draft/SKILL.md`.
Use when drafting a general engineering plan, breaking a multi-step task into
phases/waves, maintaining `.planning/PLAN-REGISTRY.md`, or writing an
`orchestrate.md` prompt.

Follow `.agents/skills/draft/SKILL.md` for questioning mode (`deep` /
`conversational`) and the Draft → Agree → Save lifecycle. Once the draft
artifact is approved, save:

- `.planning/{session-name}/plan.md`
- `.planning/{session-name}/orchestrate.md` (or split
  `orchestrate-local.md` / `orchestrate-cloud.md`)
- New/updated rows in `.planning/PLAN-REGISTRY.md` (`not started`)

## Directory Layout

All plan documents live in the top-level `.planning/` folder.
Planning documents are Markdown (`.md`) unless otherwise requested.

```
.planning/
├── PLAN-REGISTRY.md
└── {session-name}/
    ├── plan.md
    ├── orchestrate.md
    └── {kind}-{id}.md   # optional sibling design docs (e.g. from add-fragment.md)
```

- `orchestrate.md` is prompt-only; may be split into
  `orchestrate-local.md` / `orchestrate-cloud.md`
- `{session-name}` is a kebab-case folder named after the
  session's idea (e.g. `.planning/auth-refactor/`)

## PLAN-REGISTRY.md

Create `.planning/PLAN-REGISTRY.md` and maintain it for every plan:

- Add a row when a plan is created
- Update statuses as work starts, waves/phases finish,
  and plans are finished or cancelled

Format it as a Markdown table:

- Put the plan name on its own row
- Then one row for phase (leave the Plan cell empty)
- Then one row per wave in that phase prefixed with location e.g. `[CLOUD] {wave-name}` or `[LOCAL] {wave-name}` (leave the Plan cell empty)

Rules:
- Track phase/wave-level progress only (do not list individual low-level tasks)
- Add an empty row between plans
- Never delete rows (change their status instead)

| Plan          | Phase / Wave             | Status        | Details                        |
| ------------- | ------------------------ | ------------- | ------------------------------ |
| {Plan 1 name} |                          | {plan-status} | {optional one-line summary}    |
|               | {Phase 1 name}           |               |                                |
|               | [CLOUD] {Wave 1}         | {wave-status} | {optional notes}               |
|               | [LOCAL] {Wave 2}         | {wave-status} |                                |
|               |                          |               |                                |
|               | {Phase 2 name}           |               |                                |
|               | [CLOUD] {Wave 1}         | {wave-status} | {optional notes}               |
|               |                          |               |                                |
| {Plan 2 name} |                          | {plan-status} | {optional one-line summary}    |
|               | {Phase 1 name}           |               |                                |
|               | [CLOUD] {Wave 1}         | {wave-status} | {optional notes}               |
|               | [CLOUD] {Wave 2}         | {wave-status} |                                |

Wave Status values (use exactly one):

- `not started` — plan created, nothing started
- `started` — work in progress
- `finished` — all tasks of this wave are complete
- `cancelled` — abandoned before completion

Plan status values (use exactly one):

- blank - not yet done, write nothing
- `done` — all waves are finished
- `cancelled` — abandoned before completion


## Session Plan File (`plan.md`)

Inside each session folder, place `plan.md` grouping work as
**Phase → Wave → Task**: a phase contains waves;
a wave contains tasks.

Every task must be:

1. **AI-intent oriented**
   - Written for an AI model to execute,
     not for human readability.
2. **Thoroughly thought out**
   - Fully specified and broken down during planning
     so **flash models can safely implement them most of the time**.
   - Use `pro` only for the few genuinely high-risk,
     high-complexity tasks that cannot be decomposed.
   - For everything else, break complex work into smaller,
     simpler subtasks during planning so implementation is
     straightforward and flash-tier models can handle it
     without design-quality trade-offs.
3. **Model-tier tagged**
   - Suggested tier: `pro`, `flash`, or `flash_lite`
     (matches `invoke_subagent`; `flash-lite` accepted if already used).
   - Default to `flash` unless the task is high-risk/high-complexity
     and truly requires `pro`.
4. **Location tagged**
   - `[LOCAL]` only if the task strictly requires on-premise/local
     execution; otherwise `[CLOUD]` (default).
   - The cloud environment has most tools needed to build
     the entire project, so use `[LOCAL]` sparingly.
5. **Location and model-tier summary**
   - Before the task list, add a summary table of the task counts for each location and model-tier

  | Location | pro | flash | flash_lite | total |
  | :------: | :-: | :---: | :--------: | :---: |
  |  CLOUD   |  2  |   4   |     2      |  **8**  |
  |  LOCAL   |  1  |   0   |     2      |  **3**  |

Example phase, wave, and task entries (one empty line between tasks):

```markdown
## Phase 1: Auth Endpoints

### Wave 1.1: Login & Logout

- [T-01] Implement login endpoint - **[CLOUD] [flash]**
  Accept POST /login, validate credentials, return JWT.
  Test everything according to the guidelines.

- [T-02] Implement logout endpoint - **[CLOUD] [flash]**
  Accept POST /logout, revoke/clear the session token, return 204.
  Test everything according to the guidelines.
```

## Orchestration Prompt File (`orchestrate.md`)

Inside each session folder, add a separate prompt-only file
(`orchestrate.md`; split into `orchestrate-local.md` and
`orchestrate-cloud.md` if needed).

The file must contain **only** the prompt text meant to be copied
and pasted into a new chat session (`select all → copy → paste`).

It must instruct the orchestration agent to:

- Read `plan.md` (treat it as read-only during execution) and execute
  tasks wave by wave, in order. Track progress in `PLAN-REGISTRY.md`
  (and `checkpoint.md` when checkpointing).
- Use each task's suggested model tier and honor its
  `[LOCAL]` / `[CLOUD]` tag.
- When **executing in a cloud/ephemeral sandbox** (e.g., Google AI
  Studio, regardless of whether the task is tagged `[CLOUD]` or
  `[LOCAL]`), checkpoint after each completed task. Detect using the
  same check as `.instructions/Godot.md`
  (`command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1`
  — if Docker is unavailable, assume a cloud sandbox):
  - Flush all edits cleanly to disk with no partial state or stray
    scratch files.
  - Overwrite one rolling resume file
    (`.planning/{session-name}/checkpoint.md`) recording:
    last completed task ID + summary, modified files, last
    verification command + result (or `skipped`), next task ID,
    and any notes/blockers.
  - Trigger/update one rolling snapshot via whichever mechanism the
    environment supports:
    - Platform snapshot/checkpoint save action (when available in
      Google AI Studio or similar sandboxes).
    - Single rolling WIP commit on `wip/{session-name}` (when git
      is writable; push only if a remote + credentials are
      configured and authorized — never force-push `main`).
    - Never dump tarballs or duplicate `git diff` patches into the
      tracked repo tree.
  - If a task fails or token quota appears close, stop cleanly
    after finishing the checkpoint instead of starting the next
    task.
  - Delete `.planning/{session-name}/checkpoint.md` when the plan
    finishes (or before the final commit/push).
- Update `PLAN-REGISTRY.md` when work starts,
  when a phase/wave finishes, and when the plan ends
  (`finished`/`done` or `cancelled`).
- Before marking the plan `finished`/`done`, check whether the session
  produced durable, reusable project knowledge.
  - If so, invoke the `capture` skill
    (`.agents/skills/capture/SKILL.md`) to propose candidates
    and wait for approval before saving.
  - Skip if nothing qualifies.

The orchestration agent owns registry maintenance during execution.
