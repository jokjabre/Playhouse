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
| [garage-redesign](garage-redesign/PLAN.md) | W0 — Baseline & guardrails | finished | T0.1 baseline green (no-git) |
| | W1 — Schema, types & slot resolver (Contracts + TS + Godot) | finished | T1.1–T1.3 green (no-git) |
| | W2 — Godot Showroom scene swap, shader tint & camera | finished | T2.1–T2.3 green (no-git) |
| | W3 — Web Bridge contract, React sync & Web export | finished | T3.1–T3.3 green (no-git) |
| | W4 — Garage 3D Showroom UI redesign (React) | finished | T4.1–T4.3 green (no-git) |
| | W5 — Remove User Car from HUD/Lineup/Workshop & cleanup | finished | T5.1–T5.3 green (no-git) |
| | W6 — Docs, automated verification & local sign-off | finished | T6.1–T6.2 green + visual fixes verified; awaiting T6.3 |

