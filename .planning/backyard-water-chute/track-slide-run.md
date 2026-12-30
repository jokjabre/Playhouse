# Slide Run (`slide-run`)
<!-- Approved fragment spec (Rev 2) matching docs/templates/track.template.md (Option B) -->

Direct, punchy downhill slide silhouette delivering a crisp ~10–15 second run from start mouth to finale: fast straight-and-gentle-bend plunge with zero stunt clutter. Generic and reusable with both `water-chute` and `toy-plastic`.

---

## Option B — New Track Style (`slide-run`)

- **ID:** `slide-run`
- **Display Name / Subtitle:** `Slide Run` — `Fast downhill slide with gentle sweeps — no loops or gaps`
- **Badge:** `Slide`
- **Traits:** `["continuous-road", "high-speed"]`
- **Piece Weight Profile:**
  - **High Weight:** `steep-plunge`, `long-straight`, `fast-straight`
  - **Medium / Low Weight:** gentle `sweeping-turn`, mild `camelback-hills`
  - **Zero Weight (Excluded):** `loop-combo`, `jump-combo`, `show-jump-series`, `descending-helix`, `s-chicane`
- **Topology Notes:** Works on `sprint` and `endless` (naturally pairs with `short` length `120..240m` and `downhill` elevation for a ~10–14s run per car). Continuous road — no gaps or vertical loops.
- **`auto` Camera Shot Bias:** `{ "tv": 1.15, "flyby": 1.3, "chase": 0.9, "front": 0.85, "orbit": 0.75, "loop-crane": 0.0 }`

### Propagation & Opt-In Checklist
- [x] Opt-in review: Compatible with `toy-plastic` and `water-chute`, and with `backyard`, `over-sea`, and `kids-bedroom`.
- [x] Distinct visual & driving identity (does not duplicate `highway`, `flow`, or `hill-jumps`; specifically targets short, punchy downhill runs with zero loops/gaps/helixes).
- [ ] Update `tv-godot/assets/contracts/scene-catalog.json` (`trackStyles[]`) (`[T-01]`).
- [ ] Add `slide-run` piece weights in `TrackGenerator` (`[T-04]`).
- [ ] Add `slide-run` preview art in `CardArtBadge` (`[T-10]`).
