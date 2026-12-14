# Playhouse URL Query Parameters

Playhouse supports URL query parameters for deep-linking into the Phone/PC Remote, loading shared Community Shows, overriding show/track settings, tuning WebGL quality, and enabling developer previews.

---

## Routes & Cloud (`src/App.tsx`)

| Parameter | Accepted Values | Behavior / Default | Example |
| :--- | :--- | :--- | :--- |
| `remote` | Empty or 6-char room code | Opens the Phone/PC Remote Controller view instead of the 3D show and pre-fills the room code when provided. | `?remote=AB12CD` |
| `show` | Firestore document ID | Loads a shared Community Show preset on startup. | `?show=<id>` |

## Show, Track & Fleet Overrides (`src/App.tsx`)

| Parameter | Accepted Values | Behavior / Default | Example |
| :--- | :--- | :--- | :--- |
| `style` | `anything`, `show-jumping`, `jumps-slopes`, `grand-flow`, `stunt-park`, `base-jump`, `custom`, `endless-no-finish` | Overrides `trackStyleId` from the active session. | `?style=stunt-park` |
| `cars` | `1`–`16` (clamped integer) | Overrides `carCount` from the active session. | `?cars=8` |
| `lanes` | `1`–`10` (clamped integer) | Overrides `physics.trackLanes` from the active session. | `?lanes=4` |
| `start` | `show` \| `race` | Overrides `startMode` (staggered show vs. full-pack race). | `?start=race` |
| `fleet` | `rainbow`, `police-chase`, `fire-rescue`, `emergency-mix`, `muscle-monster`, `all-police`, `custom` | Overrides `fleetId` from the active session. | `?fleet=police-chase` |
| `lighting` | `day` \| `sunset` \| `night` | Overrides `lightingMode` from the active session. | `?lighting=night` |
| `seed` | Positive integer | Sets the initial procedural track seed. | `?seed=4242` |

## Graphics & Performance (`src/rendering/graphicsProfile.ts`)

| Parameter | Accepted Values | Behavior / Default | Example |
| :--- | :--- | :--- | :--- |
| `quality` | `high` \| `medium` \| `tv` \| `auto` | Session-only override over the saved local quality preference (`tv` selects `tv-low`, `auto` re-runs hardware detection), unless running on software WebGL. | `?quality=tv` |
| `maxfps` | `0` (uncapped) or `15`–`240` | Overrides the `requestAnimationFrame` FPS cap (ignored on software WebGL). | `?maxfps=60` |
| `bloom` | `0` | Disables desktop selective bloom post-processing. | `?bloom=0` |

## Engine, Preview & Debug (`src/App.tsx`, `src/rendering/RaceViewport.tsx`)

| Parameter | Accepted Values | Behavior / Default | Example |
| :--- | :--- | :--- | :--- |
| `debug` | `1` | Shows extended debug telemetry in the FPS counter overlay. | `?debug=1` |
| `worker` | `1` | Opts into running physics in a Web Worker (disabled on software WebGL). | `?worker=1` |
| `water` | `1` | Spawns cars ~20 m before the finish on non-endless courses at 16.5 m/s with a 0.2 s countdown to preview the water splashdown finale. | `?water=1` |

---

## Common Examples

- **Android TV / low-power mode:** `?quality=tv`
- **Night Police Chase:** `?fleet=police-chase&lighting=night&cars=6&seed=101`
- **Water Finale preview:** `?water=1`
- **Phone / PC Remote:** `?remote=AB12CD`

> **Note on Android TV:** The native Android TV wrapper (`android-tv/`) loads the base Playhouse URL with its `PlayhouseAndroidTV/1.0` User-Agent string. On first launch (when no local preference is saved), Playhouse auto-detects the appropriate tier, saves it locally, and hides the in-app APK download card; any later **Graphics Quality** change in Show Controls or Studio → Visuals is remembered across restarts.
