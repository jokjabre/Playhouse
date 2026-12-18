# T05: Shows & Community Wide Panel (`ShowsPanel`)

- **Recommended Executing Agent:** `flash`
- **Execution Environment:** **Google AI Studio** (pure TypeScript/React)
- **Wave:** 2 (can run in parallel with T04, T06, T07, T08)
- **Dependencies:** T01

## Objective

Create a dedicated, spacious **Shows & Community Panel** (`src/ui/menus/ShowsPanel.tsx`) that unifies preset selection, saving/updating, JSON import/export, community browsing, publishing, and factory reset — eliminating the duplicated preset lists across `QuickDrawer` and `StudioDrawer > Show`, and giving `CommunityBrowser` proper desktop width.

## Scope & Exact Changes

1. **Create `src/ui/menus/ShowsPanel.tsx`:**
   - Desktop layout: Wide left slide-over (`w-full md:w-[560px] lg:w-[640px]`, `fixed inset-y-0 left-0 z-30`) with backdrop click-to-close or clean close button (`X` / `Esc`), dark glass surface (`rgba(15, 23, 42, 0.94)`).
   - **Header:** Title ("Shows & Community"), active show subtitle, close button (`data-tv-autofocus="true"`).
   - **Top Tab Bar (2 tabs):**
     - `My Shows` (Built-in + User Saved Shows)
     - `Community` (renders `CommunityBrowser` with `compact={false}` so desktop gets a roomy multi-column grid!)
   - **My Shows Tab Contents:**
     - **Save / Update Bar:** Inline text input + "Save As" button, plus "Update `<activeShow.name>`" button when `!activeShow.builtIn`.
     - **Preset Library (`ShowPresetList`):** Built-in + user shows with Favorites pinned to top, star toggle, 1-click load, and delete button for user presets.
     - **Share & Portability Footer:**
       - `Export JSON` & `Import JSON` (reusing `serializeShowPreset` / `parseShowPresetJson` from `../../storage`)
       - `Publish to Community` button (`onOpenPublishModal`)
       - `Reset All to Factory` button with 2-step confirmation (same safety UX as `ShowTab.tsx`).
     - Inline status/toast banner for Save / Import / Export / Reset feedback.

2. **Check `src/ui/community/CommunityBrowser.tsx`:**
   - Read it briefly to verify how `compact={false}` renders on a 560–640px wide panel; adjust grid columns (e.g., `grid-cols-1 md:grid-cols-2`) if needed so cards look crisp on desktop.

## Constraints

- Presentation-only React component (`AGENTS.md` §1).
- Do NOT wire into `App.tsx` yet (that happens cleanly in `T09`); ensure `ShowsPanel.tsx` compiles cleanly with zero lint/type errors.
- Preserve every single feature currently in `ShowTab.tsx` (except `SeedLockControl`, which moves to `Inspector > Track` in `T07`, and `Send to TV`, which moves to `TvDevicesModal` in `T06`).

## Acceptance Criteria

- `src/ui/menus/ShowsPanel.tsx` exports `ShowsPanel` with clean TypeScript props.
- All preset features (select, favorite, delete, save as, update, export JSON, import JSON, publish, community browse, factory reset) are present with zero duplication.
- `npm run lint`, `npm test`, and `npm run build` pass.
