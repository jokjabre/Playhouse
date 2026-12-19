import {
  Camera,
  Car,
  Gauge,
  Palette,
  Route,
  SlidersHorizontal,
  X,
} from 'lucide-react';
import { useState } from 'react';
import type { RecorderStatus } from '../../rendering/recorder/types';
import { DEFAULT_CUSTOM_CAMERA_RIG } from '../../storage';
import type {
  DriveMode,
  ShowPreset,
  ViewportFraming,
} from '../../types';
import { ShowSaveBar } from '../controls/ShowSaveBar';
import type { LineupRowId } from '../lineup/NowPlayingTab';
import { CameraDirectorTab } from './CameraDirectorTab';
import { FleetTab } from './FleetTab';
import { LookAndSoundTab } from './LookAndSoundTab';
import { type PackNudgeKind, PhysicsTab } from './PhysicsTab';
import { TabContextHeader } from './TabContextHeader';
import { TrackTab } from './TrackTab';

export type WorkshopTabId = 'track' | 'cars' | 'physics' | 'look' | 'camera';

interface WorkshopDrawerProps {
  activeShow: ShowPreset;
  isModified?: boolean;
  initialTab?: WorkshopTabId;
  currentSeed?: number;
  driveMode: DriveMode;
  viewportFraming?: ViewportFraming;
  cleanRecordingMode?: boolean;
  recorderSupported?: boolean;
  recorderStatus?: RecorderStatus;
  recordedSeconds?: number;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  onSaveShow?: (name: string) => void;
  onSelectDriveMode: (nextMode: DriveMode) => void;
  onOpenGarage: () => void;
  onOpenLineupRow?: (rowId: LineupRowId) => void;
  onNudgePack: (kind: PackNudgeKind) => void;
  onToggleSeedLock?: () => void;
  onApplySeed?: (seed: number) => void;
  onReplaySeed?: () => void;
  onChangeFraming?: (framing: ViewportFraming) => void;
  onToggleCleanMode?: () => void;
  onStartRecord?: () => void;
  onStopRecord?: () => void;
  onTabChange?: (tab: WorkshopTabId) => void;
  onClose: () => void;
}

const WORKSHOP_TABS: Array<{ id: WorkshopTabId; label: string }> = [
  { id: 'track', label: 'Track' },
  { id: 'cars', label: 'Cars' },
  { id: 'physics', label: 'Physics' },
  { id: 'look', label: 'Look' },
  { id: 'camera', label: 'Camera' },
];

function WorkshopTabIcon({ id }: { id: WorkshopTabId }) {
  if (id === 'track') return <Route className="w-3.5 h-3.5" />;
  if (id === 'cars') return <Car className="w-3.5 h-3.5" />;
  if (id === 'physics') return <Gauge className="w-3.5 h-3.5" />;
  if (id === 'look') return <Palette className="w-3.5 h-3.5" />;
  return <Camera className="w-3.5 h-3.5" />;
}

export function WorkshopDrawer({
  activeShow,
  isModified = false,
  initialTab = 'track',
  currentSeed = 1,
  driveMode,
  viewportFraming = 'fill',
  cleanRecordingMode = false,
  recorderSupported = false,
  recorderStatus = 'idle',
  recordedSeconds = 0,
  onChangeShow,
  onSaveShow,
  onSelectDriveMode,
  onOpenGarage,
  onOpenLineupRow,
  onNudgePack,
  onToggleSeedLock = () => {},
  onApplySeed = () => {},
  onReplaySeed = () => {},
  onChangeFraming = () => {},
  onToggleCleanMode = () => {},
  onStartRecord = () => {},
  onStopRecord = () => {},
  onTabChange,
  onClose,
}: WorkshopDrawerProps) {
  const [activeTab, setActiveTab] = useState<WorkshopTabId>(initialTab);

  const handleSelectTab = (tab: WorkshopTabId) => {
    setActiveTab(tab);
    onTabChange?.(tab);
  };

  return (
    <aside
      role="dialog"
      aria-label="Workshop"
      data-testid="workshop-drawer"
      className="fixed inset-y-0 right-0 z-30 w-full md:w-[420px] border-l border-white/15 bg-slate-900/90 backdrop-blur-md text-slate-100 shadow-2xl flex flex-col safe-area-inset"
    >
      {/* Compact Header */}
      <div className="px-4 py-3 border-b border-white/10 flex items-center justify-between gap-2 shrink-0">
        <div className="min-w-0">
          <h2 className="font-display font-bold text-sm tracking-wide text-white flex items-center gap-1.5">
            <SlidersHorizontal className="w-4 h-4 text-[#FF5A0A] shrink-0" />
            <span>Workshop</span>
          </h2>
          <p className="text-[10px] text-slate-400 truncate">{activeShow.name}</p>
        </div>

        <button
          type="button"
          data-testid="workshop-close"
          data-tv-autofocus="true"
          aria-label="Close Workshop"
          title="Close Workshop"
          onClick={onClose}
          className="min-w-[40px] min-h-[40px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600/80 flex items-center justify-center cursor-pointer text-slate-200 shrink-0"
        >
          <X className="w-5 h-5" />
        </button>
      </div>

      {/* Modified Indicator & Save / Save as… */}
      {isModified && onSaveShow && (
        <ShowSaveBar
          showId={activeShow.id}
          showName={activeShow.name}
          builtIn={Boolean(activeShow.builtIn)}
          isModified={isModified}
          onSaveShow={onSaveShow}
          variant="inline"
        />
      )}

      {/* 5-Tab Icon Rail */}
      <div
        role="tablist"
        aria-label="Workshop Sections"
        className="px-3 py-2 border-b border-white/10 grid grid-cols-5 gap-1 shrink-0"
      >
        {WORKSHOP_TABS.map((tab) => {
          const active = activeTab === tab.id;
          return (
            <button
              key={tab.id}
              id={`workshop-tab-${tab.id}`}
              type="button"
              role="tab"
              aria-selected={active}
              aria-controls={`workshop-panel-${tab.id}`}
              data-testid={`workshop-tab-${tab.id}`}
              onClick={() => handleSelectTab(tab.id)}
              className={`min-h-[42px] rounded-lg px-1 py-1.5 text-[10px] font-display font-bold flex flex-col items-center justify-center gap-0.5 cursor-pointer transition-colors ${
                active
                  ? 'bg-[#FF5A0A] text-white shadow'
                  : 'bg-slate-800/70 text-slate-300 hover:bg-slate-800 hover:text-white'
              }`}
            >
              <WorkshopTabIcon id={tab.id} />
              <span className="truncate max-w-full">{tab.label}</span>
            </button>
          );
        })}
      </div>

      {/* Active Tab Body */}
      <div
        id={`workshop-panel-${activeTab}`}
        role="tabpanel"
        aria-labelledby={`workshop-tab-${activeTab}`}
        className="flex-1 overflow-y-auto px-4 py-4"
      >
        {onOpenLineupRow && (
          <TabContextHeader
            tabId={activeTab}
            activeShow={activeShow}
            onOpenLineupRow={onOpenLineupRow}
          />
        )}
        {activeTab === 'track' && (
          <TrackTab
            activeShow={activeShow}
            currentSeed={currentSeed}
            onChangeShow={onChangeShow}
            onToggleSeedLock={onToggleSeedLock}
            onApplySeed={onApplySeed}
            onReplaySeed={onReplaySeed}
          />
        )}
        {activeTab === 'cars' && (
          <FleetTab
            activeShow={activeShow}
            driveMode={driveMode}
            onChangeShow={onChangeShow}
            onSelectDriveMode={onSelectDriveMode}
            onOpenGarage={onOpenGarage}
          />
        )}
        {activeTab === 'physics' && (
          <PhysicsTab
            activeShow={activeShow}
            onChangeShow={onChangeShow}
            onNudgePack={onNudgePack}
          />
        )}
        {activeTab === 'look' && (
          <LookAndSoundTab
            activeShow={activeShow}
            onChangeShow={onChangeShow}
          />
        )}
        {activeTab === 'camera' && (
          <CameraDirectorTab
            cameraMode={activeShow.cameraMode}
            customCamera={activeShow.customCamera}
            viewportFraming={viewportFraming}
            cleanRecordingMode={cleanRecordingMode}
            recorderSupported={recorderSupported}
            recorderStatus={recorderStatus}
            recordedSeconds={recordedSeconds}
            onSelectCameraMode={(cameraMode) =>
              onChangeShow((prev) => ({ ...prev, cameraMode }))
            }
            onChangeCustomCamera={(customCamera) =>
              onChangeShow((prev) => ({ ...prev, cameraMode: 'custom', customCamera }))
            }
            onResetCustomCamera={() =>
              onChangeShow((prev) => ({
                ...prev,
                customCamera: { ...DEFAULT_CUSTOM_CAMERA_RIG },
              }))
            }
            onChangeFraming={onChangeFraming}
            onToggleCleanMode={onToggleCleanMode}
            onStartRecord={onStartRecord}
            onStopRecord={onStopRecord}
          />
        )}
      </div>
    </aside>
  );
}
