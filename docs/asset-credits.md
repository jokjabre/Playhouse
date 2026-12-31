# Third-Party 3D Asset Credits

Canonical attribution ledger for external 3D models shipped under
`tv-godot/assets/models/` (required by `CC-BY-4.0` license terms).

Every model added through `.agents/skills/import-car-glb/SKILL.md` MUST be
recorded here with its original title, author, license, source URL, and
summary of modifications.

## Vehicles (`tv-godot/assets/models/`)

| Playhouse Chassis ID(s) | Original Title | Author | License | Source | Modifications |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `apollo-gt`, `apollo-police` | *2009 \| Gumpert Apollo S Interceptor \| THX FOR 1K* | kevin (ケビン) | CC-BY-4.0 | https://sketchfab.com/3d-models/2009-gumpert-apollo-s-interceptor-thx-for-1k-5de4436bddf242e590250d832ab559fd | Flattened and aligned to Playhouse chassis envelope (`+Z` forward, `Y=0` ground). `apollo-gt`: stripped wheels, interior, antennas, cop gear, and textures; remapped UVs and `UV2` material IDs. `apollo-police`: kept cop hardware, patched department/plate markings, baked albedo and left/right strobe mask, and extracted normalized front-left wheel. |
| `phoenix-71`, `phoenix-police` | *Phoenix 455 '71 Interceptor - Low poly model* | Daniel Zhabotinsky | CC-BY-4.0 | https://sketchfab.com/3d-models/phoenix-455-71-interceptor-low-poly-model-fbd5b96599944932a71fc8c81291253c | Flattened and aligned to Playhouse chassis envelope. `phoenix-71`: stripped wheels, interior, antennas, cop gear, and textures; remapped UVs and `UV2` material IDs. `phoenix-police`: kept cop hardware, sanitized plate/badge markings, baked albedo and left/right strobe mask, and extracted normalized front-left wheel. |
| `saba-v12`, `saba-police` | *Saba V12 '95 Interceptor - Low poly model* | Daniel Zhabotinsky | CC-BY-4.0 | https://sketchfab.com/3d-models/saba-v12-95-interceptor-low-poly-model-63aa215521334cef9c4d8c4c391252ad | Flattened and aligned to Playhouse chassis envelope. `saba-v12`: stripped wheels, interior, antennas, cop gear, and textures; remapped UVs and `UV2` material IDs. `saba-police`: kept cop hardware, stripped whip antenna, sanitized plate/badge markings, baked albedo and left/right strobe mask, and extracted normalized front-left wheel. |
| `gallo-99`, `gallo-police` | *Gallo '99 Interceptor - Low poly model* | Daniel Zhabotinsky | CC-BY-4.0 | https://sketchfab.com/3d-models/gallo-99-interceptor-low-poly-model-cd19005ea4c5415d834adebdd6c9bb56 | Flattened and aligned to Playhouse chassis envelope. `gallo-99`: stripped wheels, interior, antennas, cop gear, and textures; remapped UVs and `UV2` material IDs. `gallo-police`: kept bullbar and roof lightbar, skipped floating badge and plate decal quads (`Carbadges_misc_U`, `Numberplates_Misk_U`), baked albedo and left/right strobe mask, and extracted normalized front-left wheel. |
| `challenger-srt` | *(FREE) Dodge Challenger SRT* | SDC PERFORMANCE | CC-BY-4.0 | https://sketchfab.com/3d-models/free-dodge-challenger-srt-38a1fd572beb433fa2d26d8c1070c8fa | Flattened and aligned to Playhouse chassis envelope (`racer` mode). Stripped wheels, brake/bolt hardware, opaque `alphaMode=BLEND` headlight lens cover (`Glace`), and textures; remapped material IDs and top/side livery UVs. |

## Attribution Format for New Models

```markdown
| `<chassis-id>` | *<Original Title>* | <Author> | <CC0 / CC-BY-4.0> | <Source URL> | <Summary of changes> |
```
