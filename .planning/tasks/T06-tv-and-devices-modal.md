# T06: Unified TV & Devices Modal (`TvDevicesModal`)

- **Recommended Executing Agent:** `flash_lite`
- **Execution Environment:** **Google AI Studio** (pure TypeScript/React)
- **Wave:** 2 (can run in parallel with T04, T05, T07, T08)
- **Dependencies:** T01

## Objective

Create a single, clean **TV & Devices Modal** (`src/ui/remote/TvDevicesModal.tsx`) that consolidates all TV/Remote/Display-mode settings previously scattered across 3 places in `QuickDrawer` and `StudioDrawer`.

## Scope & Exact Changes

1. **Create `src/ui/remote/TvDevicesModal.tsx`:**
   - Centered responsive modal (`max-w-[520px] w-full`) with backdrop overlay, Escape/close button (`data-tv-autofocus="true"`), and `role="dialog" aria-label="TV and Devices"`.
   - **Section 1 — Living Room & Remote:**
     - **Send Active Show to TV** button (shows saved TV room code if present, calls `onSendToTv(activeShow)`).
     - **Pair Phone / PC Remote** button (shows live paired room code badge when `remoteRoomCode` is active, calls `onOpenPairModal`).
   - **Section 2 — TV Display & Kiosk Behavior:**
     - **TV Auto-Variety** toggle (`activeShow.autoVariety`, with concise 1-line explanation: rotates shows automatically between rounds).
     - **Auto-Hide HUD** toggle (`cleanTvView`, with concise 1-line explanation: fades toolbar after 5 seconds of mouse inactivity).
   - **Section 3 — Native Android TV App:**
     - Embeds the existing `TvAppDownloadCard` component cleanly at the bottom.
     - Also optionally shows `PWAInstallButton` (if installable) so desktop PWA install is discoverable without cluttering the live canvas.

## Constraints

- Presentation-only React component (`AGENTS.md` §1).
- Do NOT touch `RemoteControllerView` or break the Phone Remote exclusion rule.
- Do NOT wire into `App.tsx` yet (that happens in `T09`).

## Acceptance Criteria

- `src/ui/remote/TvDevicesModal.tsx` exports `TvDevicesModal` with clean TypeScript props.
- Consolidates Send to TV, Pair Remote, TV Auto-Variety, Auto-Hide HUD, and Android TV APK download into one logical modal.
- `npm run lint`, `npm test`, and `npm run build` pass.
