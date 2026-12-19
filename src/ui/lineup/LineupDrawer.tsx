import { LayoutList, Library, PlayCircle, X } from 'lucide-react';
import { useEffect, useState } from 'react';
import type { DriveMode, ShowPreset } from '../../types';
import { ShowSaveBar } from '../controls/ShowSaveBar';
import { isBackKey } from '../navigation/tvNavigation';
import type { WorkshopTabId } from '../workshop/WorkshopDrawer';
import { type LibrarySubTabId, LibraryTab } from './LibraryTab';
import { type LineupRowId, NowPlayingTab } from './NowPlayingTab';

export type LineupTabId = 'now' | 'library';

export interface LineupDrawerProps {
  activeShow: ShowPreset;
  isModified?: boolean;
  allPresets: ShowPreset[];
  favoriteIds: string[];
  autoVariety: boolean;
  driveMode: DriveMode;
  useCustomPlayerCar: boolean;
  initialTab?: LineupTabId;
  initialRow?: LineupRowId | null;
  initialLibrarySubTab?: LibrarySubTabId;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  onShuffleTrack: () => void;
  onSelectDriveMode: (nextMode: DriveMode) => void;
  onToggleUseCustomPlayerCar: (value: boolean) => void;
  onOpenGarage: () => void;
  onEditInWorkshop: (tab: WorkshopTabId) => void;
  onSelectPreset: (preset: ShowPreset) => void;
  onSaveShow?: (name: string) => void;
  onSaveShowAs: (name: string) => void;
  onDeletePreset: (id: string) => void;
  onToggleFavorite: (id: string) => void;
  onToggleAutoVariety: (value: boolean) => void;
  onOpenPublishModal?: () => void;
  onClose: () => void;
}

export function LineupDrawer({
  activeShow,
  isModified = false,
  allPresets,
  favoriteIds,
  autoVariety,
  driveMode,
  useCustomPlayerCar,
  initialTab = 'now',
  initialRow = null,
  initialLibrarySubTab = 'my-shows',
  onChangeShow,
  onShuffleTrack,
  onSelectDriveMode,
  onToggleUseCustomPlayerCar,
  onOpenGarage,
  onEditInWorkshop,
  onSelectPreset,
  onSaveShow,
  onSaveShowAs,
  onDeletePreset,
  onToggleFavorite,
  onToggleAutoVariety,
  onOpenPublishModal,
  onClose,
}: LineupDrawerProps) {
  const [activeTab, setActiveTab] = useState<LineupTabId>(initialTab);

  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape' || isBackKey(e)) {
        e.preventDefault();
        onClose();
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [onClose]);

  return (
    <>
      {/* Mobile-only backdrop */}
      <div
        className="fixed inset-0 z-20 bg-slate-950/45 backdrop-blur-[2px] md:hidden"
        aria-hidden="true"
        onClick={onClose}
      />

      {/* Left Slide-Over Drawer */}
      <aside
        role="dialog"
        aria-label="Lineup"
        data-testid="lineup-drawer"
        className="fixed inset-y-0 left-0 z-30 w-full md:w-[480px] md:border-r border-white/15 bg-slate-900/90 backdrop-blur-md text-slate-100 shadow-2xl flex flex-col safe-area-inset"
      >
        {/* Header */}
        <div className="px-4 py-3 border-b border-white/10 flex items-center justify-between gap-3 shrink-0">
          <div className="flex items-center gap-2.5 min-w-0">
            <div className="w-8 h-8 rounded-xl bg-[#FF5A0A]/15 border border-[#FF5A0A]/35 flex items-center justify-center text-[#FF5A0A] shrink-0">
              <LayoutList className="w-4 h-4" />
            </div>
            <div className="min-w-0">
              <h2 className="font-display font-bold text-base tracking-wide text-white truncate">
                Lineup
              </h2>
              <p className="text-[11px] text-slate-400 truncate">
                Active: <span className="text-slate-200 font-medium">{activeShow.name}</span>
              </p>
            </div>
          </div>

          <button
            type="button"
            data-testid="lineup-close"
            data-tv-autofocus="true"
            aria-label="Close Lineup"
            title="Close Lineup"
            onClick={onClose}
            className="min-w-[40px] min-h-[40px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600/80 flex items-center justify-center cursor-pointer text-slate-200 shrink-0"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        {/* Top Tab Bar */}
        <div
          role="tablist"
          aria-label="Lineup Sections"
          className="px-4 py-2 border-b border-white/10 grid grid-cols-2 gap-2 shrink-0"
        >
          <button
            type="button"
            id="lineup-tab-now"
            role="tab"
            data-testid="lineup-tab-now"
            aria-selected={activeTab === 'now'}
            aria-controls="lineup-panel-now"
            onClick={() => setActiveTab('now')}
            className={`min-h-[40px] rounded-xl text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
              activeTab === 'now'
                ? 'bg-[#FF5A0A] text-white shadow-sm'
                : 'bg-slate-800/80 text-slate-300 hover:bg-slate-700 hover:text-white'
            }`}
          >
            <PlayCircle className="w-3.5 h-3.5" />
            <span>Now Playing</span>
          </button>

          <button
            type="button"
            id="lineup-tab-library"
            role="tab"
            data-testid="lineup-tab-library"
            aria-selected={activeTab === 'library'}
            aria-controls="lineup-panel-library"
            onClick={() => setActiveTab('library')}
            className={`min-h-[40px] rounded-xl text-xs font-display font-bold flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
              activeTab === 'library'
                ? 'bg-[#FF5A0A] text-white shadow-sm'
                : 'bg-slate-800/80 text-slate-300 hover:bg-slate-700 hover:text-white'
            }`}
          >
            <Library className="w-3.5 h-3.5" />
            <span>Library</span>
          </button>
        </div>

        {/* Active Tab Body */}
        <div
          id={`lineup-panel-${activeTab}`}
          role="tabpanel"
          aria-labelledby={`lineup-tab-${activeTab}`}
          className="flex-1 overflow-y-auto px-4 py-4"
        >
          {activeTab === 'now' ? (
            <NowPlayingTab
              activeShow={activeShow}
              driveMode={driveMode}
              useCustomPlayerCar={useCustomPlayerCar}
              initialRow={initialRow}
              onChangeShow={onChangeShow}
              onShuffleTrack={onShuffleTrack}
              onSelectDriveMode={onSelectDriveMode}
              onToggleUseCustomPlayerCar={onToggleUseCustomPlayerCar}
              onOpenGarage={onOpenGarage}
              onEditInWorkshop={onEditInWorkshop}
            />
          ) : (
            <LibraryTab
              activeShow={activeShow}
              allPresets={allPresets}
              favoriteIds={favoriteIds}
              autoVariety={autoVariety}
              initialSubTab={initialLibrarySubTab}
              onSelectPreset={onSelectPreset}
              onSaveShowAs={onSaveShowAs}
              onDeletePreset={onDeletePreset}
              onToggleFavorite={onToggleFavorite}
              onToggleAutoVariety={onToggleAutoVariety}
              onOpenPublishModal={onOpenPublishModal}
            />
          )}
        </div>

        {isModified && (
          <footer data-testid="lineup-footer">
            <ShowSaveBar
              showId={activeShow.id}
              showName={activeShow.name}
              builtIn={Boolean(activeShow.builtIn)}
              isModified={isModified}
              onSaveShow={onSaveShow ?? onSaveShowAs}
              variant="footer"
            />
          </footer>
        )}
      </aside>
    </>
  );
}
