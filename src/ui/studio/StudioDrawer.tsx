import {
  ArrowLeft,
  ArrowUp,
  Camera,
  Flame,
  Gauge,
  Palette,
  RotateCcw,
  Route,
  Shuffle,
  SlidersHorizontal,
  Sparkles,
  Tv,
  X,
  Zap,
} from 'lucide-react';
import { useState } from 'react';
import { DEFAULT_CUSTOM_CAMERA_RIG } from '../../storage';
import type { RecorderStatus } from '../../rendering/recorder/types';
import type {
  GraphicsProfileSource,
  GraphicsQuality,
  GraphicsTier,
  ShowPreset,
  ViewportFraming,
} from '../../types';
import type { StudioTabId } from '../menus/QuickDrawer';
import { CameraDirectorTab } from './CameraDirectorTab';
import { PhysicsTab } from './PhysicsTab';
import { RecorderBar } from './RecorderBar';
import { ShowTab } from './ShowTab';
import { TrackAndPackTab } from './TrackAndPackTab';
import { VisualsTab } from './VisualsTab';

interface StudioDrawerProps {
  activeShow: ShowPreset;
  savedShows: ShowPreset[];
  initialTab?: StudioTabId;
  currentSeed?: number;
  viewportFraming?: ViewportFraming;
  cleanRecordingMode?: boolean;
  recorderSupported?: boolean;
  recorderStatus?: RecorderStatus;
  recordedSeconds?: number;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  onLoadShow: (preset: ShowPreset) => void;
  onSaveShowAs: (name: string) => void;
  onDeleteShow: (id: string) => void;
  onResetFactory: () => void;
  onNudgePack: (kind: 'drop' | 'rail-kick' | 'speed-pulse') => void;
  onRestartShow: () => void;
  onShuffleTrack: () => void;
  onToggleSeedLock?: () => void;
  onApplySeed?: (seed: number) => void;
  onReplaySeed?: () => void;
  onChangeFraming?: (framing: ViewportFraming) => void;
  onToggleCleanMode?: () => void;
  onStartRecord?: () => void;
  onStopRecord?: () => void;
  onTabChange?: (tab: StudioTabId) => void;
  onOpenPublishModal?: () => void;
  onSendToTv?: (preset: ShowPreset) => void;
  savedTvRoomCode?: string | null;
  onCloseToQuickDrawer: () => void;
  onCloseToLive: () => void;
  graphicsTier: GraphicsTier;
  graphicsSource: GraphicsProfileSource;
  onSelectGraphicsQuality: (quality: GraphicsQuality) => void;
  onAutoDetectGraphicsQuality: () => void;
}

const STUDIO_TABS: Array<{ id: StudioTabId; label: string }> = [
  { id: 'show', label: 'Show' },
  { id: 'track', label: 'Track' },
  { id: 'physics', label: 'Physics' },
  { id: 'visuals', label: 'Visuals' },
  { id: 'camera', label: 'Camera' },
];

export function StudioDrawer({
  activeShow,
  savedShows,
  initialTab = 'show',
  currentSeed = 1,
  viewportFraming = 'fill',
  cleanRecordingMode = false,
  recorderSupported = false,
  recorderStatus = 'idle',
  recordedSeconds = 0,
  onChangeShow,
  onLoadShow,
  onSaveShowAs,
  onDeleteShow,
  onResetFactory,
  onNudgePack,
  onRestartShow,
  onShuffleTrack,
  onToggleSeedLock = () => {},
  onApplySeed = () => {},
  onReplaySeed = () => {},
  onChangeFraming = () => {},
  onToggleCleanMode = () => {},
  onStartRecord = () => {},
  onStopRecord = () => {},
  onTabChange,
  onOpenPublishModal,
  onSendToTv,
  savedTvRoomCode = null,
  onCloseToQuickDrawer,
  onCloseToLive,
  graphicsTier,
  graphicsSource,
  onSelectGraphicsQuality,
  onAutoDetectGraphicsQuality,
}: StudioDrawerProps) {
  const [activeTab, setActiveTab] = useState<StudioTabId>(initialTab);

  const handleSelectTab = (tab: StudioTabId) => {
    setActiveTab(tab);
    onTabChange?.(tab);
  };

  return (
    <aside
      role="dialog"
      aria-label="Director Studio"
      data-testid="studio-drawer"
      className="fixed inset-y-0 right-0 z-30 w-full sm:w-[400px] border-l border-white/15 text-slate-100 shadow-2xl flex flex-col safe-area-inset"
      style={{ backgroundColor: 'rgba(15, 23, 42, 0.94)' }}
    >
      {/* Header */}
      <div className="px-4 py-3 border-b border-white/10 flex items-center justify-between gap-2 shrink-0">
        <div className="flex items-center gap-2 min-w-0">
          <button
            type="button"
            aria-label="Back to Quick Drawer"
            title="Back to Show Controls"
            onClick={onCloseToQuickDrawer}
            className="min-w-[40px] min-h-[40px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600/80 flex items-center justify-center cursor-pointer text-slate-200 shrink-0"
          >
            <ArrowLeft className="w-4 h-4" />
          </button>
          <div className="min-w-0">
            <h2 className="font-display font-bold text-sm tracking-wide text-white flex items-center gap-1.5">
              <SlidersHorizontal className="w-4 h-4 text-[#FF5A0A]" />
              <span>Director Studio</span>
            </h2>
            <p className="text-[10px] text-slate-400 truncate">{activeShow.name}</p>
          </div>
        </div>

        <div className="flex items-center gap-1.5 shrink-0">
          {onSendToTv && (
            <button
              type="button"
              data-testid="studio-header-send-to-tv"
              aria-label="Send active show to TV"
              title={savedTvRoomCode ? `Send to TV (${savedTvRoomCode})` : 'Send to TV'}
              onClick={() => onSendToTv(activeShow)}
              className="min-h-[40px] px-2.5 rounded-xl bg-emerald-600/25 hover:bg-emerald-600/35 border border-emerald-400/50 text-xs font-display font-bold text-emerald-200 flex items-center justify-center gap-1.5 whitespace-nowrap cursor-pointer shrink-0 transition-colors"
            >
              <Tv className="w-3.5 h-3.5 text-emerald-300 shrink-0" />
              <span>TV</span>
            </button>
          )}

          <button
            type="button"
            data-testid="studio-close"
            data-tv-autofocus="true"
            aria-label="Close Director Studio"
            title="Close to Live Show"
            onClick={onCloseToLive}
            className="min-w-[40px] min-h-[40px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600/80 flex items-center justify-center cursor-pointer text-slate-200 shrink-0"
          >
            <X className="w-5 h-5" />
          </button>
        </div>
      </div>

      {/* Quick Action Bar */}
      <div className="px-3 py-2 border-b border-white/10 bg-slate-900/70 grid grid-cols-5 gap-1 shrink-0">
        <button
          type="button"
          title="Hop Test"
          onClick={() => onNudgePack('drop')}
          className="min-h-[34px] px-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[10px] font-semibold text-slate-200 flex items-center justify-center gap-1 cursor-pointer"
        >
          <ArrowUp className="w-3 h-3 text-sky-300 shrink-0" />
          <span>Hop</span>
        </button>
        <button
          type="button"
          title="Rail Bump"
          onClick={() => onNudgePack('rail-kick')}
          className="min-h-[34px] px-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[10px] font-semibold text-slate-200 flex items-center justify-center gap-1 cursor-pointer"
        >
          <Zap className="w-3 h-3 text-amber-300 shrink-0" />
          <span>Bump</span>
        </button>
        <button
          type="button"
          title="Boost Pulse"
          onClick={() => onNudgePack('speed-pulse')}
          className="min-h-[34px] px-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[10px] font-semibold text-slate-200 flex items-center justify-center gap-1 cursor-pointer"
        >
          <Flame className="w-3 h-3 text-orange-400 shrink-0" />
          <span>Boost</span>
        </button>
        <button
          type="button"
          title="Restart Show"
          onClick={onRestartShow}
          className="min-h-[34px] px-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[10px] font-semibold text-slate-200 flex items-center justify-center gap-1 cursor-pointer"
        >
          <RotateCcw className="w-3 h-3 shrink-0" />
          <span>Restart</span>
        </button>
        <button
          type="button"
          title="New Track"
          onClick={onShuffleTrack}
          className="min-h-[34px] px-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-[10px] font-semibold text-sky-300 flex items-center justify-center gap-1 cursor-pointer"
        >
          <Shuffle className="w-3 h-3 shrink-0" />
          <span>Track</span>
        </button>
      </div>

      {/* Studio Framing & Recording Bar */}
      <RecorderBar
        framing={viewportFraming}
        cleanRecordingMode={cleanRecordingMode}
        recorderSupported={recorderSupported}
        recorderStatus={recorderStatus}
        recordedSeconds={recordedSeconds}
        onChangeFraming={onChangeFraming}
        onToggleCleanMode={onToggleCleanMode}
        onStartRecord={onStartRecord}
        onStopRecord={onStopRecord}
      />

      {/* 5 Clean Tabs */}
      <div
        role="tablist"
        aria-label="Studio Sections"
        className="px-3 pt-2 pb-1.5 border-b border-white/10 grid grid-cols-5 gap-1 shrink-0"
      >
        {STUDIO_TABS.map((tab) => {
          const active = activeTab === tab.id;
          return (
            <button
              key={tab.id}
              type="button"
              role="tab"
              data-testid={`studio-tab-${tab.id}`}
              aria-selected={active}
              onClick={() => handleSelectTab(tab.id)}
              className={`min-h-[40px] rounded-lg px-1 py-1.5 text-[10px] font-display font-bold flex flex-col items-center justify-center gap-0.5 cursor-pointer transition-colors ${
                active
                  ? 'bg-[#FF5A0A] text-white shadow'
                  : 'bg-slate-800/70 text-slate-300 hover:bg-slate-800 hover:text-white'
              }`}
            >
              {tab.id === 'show' && <Sparkles className="w-3.5 h-3.5" />}
              {tab.id === 'track' && <Route className="w-3.5 h-3.5" />}
              {tab.id === 'physics' && <Gauge className="w-3.5 h-3.5" />}
              {tab.id === 'visuals' && <Palette className="w-3.5 h-3.5" />}
              {tab.id === 'camera' && <Camera className="w-3.5 h-3.5" />}
              <span className="truncate max-w-full">{tab.label}</span>
            </button>
          );
        })}
      </div>

      {/* Tab Body */}
      <div className="flex-1 overflow-y-auto px-4 py-4">
        {activeTab === 'show' && (
          <ShowTab
            activeShow={activeShow}
            savedShows={savedShows}
            currentSeed={currentSeed}
            onToggleSeedLock={onToggleSeedLock}
            onApplySeed={onApplySeed}
            onReplaySeed={onReplaySeed}
            onLoadShow={onLoadShow}
            onSaveShowAs={onSaveShowAs}
            onDeleteShow={onDeleteShow}
            onResetFactory={onResetFactory}
            onOpenPublishModal={onOpenPublishModal}
            onSendToTv={onSendToTv}
            savedTvRoomCode={savedTvRoomCode}
          />
        )}
        {activeTab === 'track' && (
          <TrackAndPackTab activeShow={activeShow} onChangeShow={onChangeShow} />
        )}
        {activeTab === 'physics' && (
          <PhysicsTab activeShow={activeShow} onChangeShow={onChangeShow} />
        )}
        {activeTab === 'visuals' && (
          <VisualsTab
            activeShow={activeShow}
            onChangeShow={onChangeShow}
            graphicsTier={graphicsTier}
            graphicsSource={graphicsSource}
            onSelectGraphicsQuality={onSelectGraphicsQuality}
            onAutoDetectGraphicsQuality={onAutoDetectGraphicsQuality}
          />
        )}
        {activeTab === 'camera' && (
          <CameraDirectorTab
            cameraMode={activeShow.cameraMode}
            customCamera={activeShow.customCamera}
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
          />
        )}
      </div>
    </aside>
  );
}
