# Plan Registry

Single source of truth for plan/phase status across all planning sessions in `.planning/`.

**Status values:** `empty` (not started) · `started` · `finished` (work complete, awaiting verification/sign-off) · `done` (verified & accepted) · `cancelled`

Orchestrators MUST update this file when a phase starts, finishes, or is cancelled, and when a new plan is created.

| Plan (session folder) | Phase / Wave | Status | Details |
| :--- | :--- | :--- | :--- |
| [world-building](world-building/README.md) | Foundations F1–F7 | — | Pre-dates this registry; status not tracked here yet. |
| [ui-declutter](ui-declutter/PLAN.md) | W0 — Baseline & guardrails | done | c049cc1 |
| | W1 — Settings modal & FPS relocation | done | 1d60cfb |
| | W2 — HUD split: corners + ribbon | done | 6764c07 |
| | W3 — Lineup drawer (Selector) | done | d4bb7b2 |
| | W4 — Workshop drawer (Editor) + deep-links | done | 45fca60 |
| | W5 — Mobile pass, docs, final verification | done | 5d7fcd3 + T5.4 signed off |
