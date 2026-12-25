import {
  Camera,
  Dices,
  Flag,
  FlaskConical,
  Lock,
  Mountain,
  Package,
  X,
} from 'lucide-react';
import { useEffect, useState } from 'react';
import type { DriveMode, SavedCarPack, Scene } from '../../types';
import { SceneSaveBar } from '../controls/SceneSaveBar';
import {
  applySurpriseMix,
  rollPillar,
  type WorkshopPillarId,
} from '../scenes/surpriseMix';
import { CameraDriveSection } from './CameraDriveSection';
import { DevLabSection } from './DevLabSection';
import { EventFinaleSection } from './EventFinaleSection';
import { PillarHeader } from './PillarHeader';
import { StageLookSection } from './StageLookSection';
import { ToyBoxSection } from './ToyBoxSection';

export type WorkshopTabId = WorkshopPillarId | 'dev';

export interface WorkshopDrawerProps {
  activeScene: Scene;
  isModified: boolean;
  initialTab?: WorkshopTabId;
  driveMode: DriveMode;
  currentSeed: number;
  devMode?: boolean;
  savedPacks?: readonly SavedCarPack[];
  activeCustomPackId?: string | null;
  onChangeScene: (updater: (prev: Scene) => Scene) => void;
  onSaveScene: (name: string) => void;
  onSelectDriveMode: (mode: DriveMode) => void;
  onSelectSavedPack?: (pack: SavedCarPack) => void;
  onOpenGarage: (slotIndex?: number) => void;
  onNudgePack: (kind: 'drop' | 'rail-kick' | 'speed-pulse') => void;
  onToggleSeedLock: () => void;
  onApplySeed: (seed: number) => void;
  onReplaySeed: () => void;
  onTabChange?: (tab: WorkshopTabId) => void;
  onClose: () => void;
}

interface PillarMeta {
  id: WorkshopPillarId;
  label: string;
  title: string;
  subtitle: string;
  icon: typeof Mountain;
}

const PILLAR_TABS: readonly PillarMeta[] = [
  {
    id: 'stage',
    label: 'Stage',
    title: 'Stage & Look',
    subtitle: 'World backdrop, time of day, and track finish.',
    icon: Mountain,
  },
  {
    id: 'event',
    label: 'Event',
    title: 'Event & Finale',
    subtitle: 'Race rules, laps, and how the run ends.',
    icon: Flag,
  },
  {
    id: 'toybox',
    label: 'Toy Box',
    title: 'Toy Box',
    subtitle: 'Track layout, car pack, feel, pace, and audio.',
    icon: Package,
  },
  {
    id: 'camera',
    label: 'Camera',
    title: 'Camera & Drive',
    subtitle: 'Broadcast angle and auto or manual driving.',
    icon: Camera,
  },
];

export function WorkshopDrawer({
  activeScene,
  isModified,
  initialTab = 'stage',
  driveMode,
  currentSeed,
  devMode = false,
  savedPacks,
  activeCustomPackId,
  onChangeScene,
  onSaveScene,
  onSelectDriveMode,
  onSelectSavedPack,
  onOpenGarage,
  onNudgePack,
  onToggleSeedLock,
  onApplySeed,
  onReplaySeed,
  onTabChange,
  onClose,
}: WorkshopDrawerProps) {
  const safeInitial: WorkshopTabId =
    initialTab === 'dev' && !devMode ? 'stage' : initialTab;
  const [activeTab, setActiveTab] = useState<WorkshopTabId>(safeInitial);
  const [lockedPillars, setLockedPillars] = useState<Set<WorkshopPillarId>>(() => new Set());

  useEffect(() => {
    setActiveTab(initialTab === 'dev' && !devMode ? 'stage' : initialTab);
  }, [initialTab, devMode]);

  const selectTab = (tab: WorkshopTabId) => {
    setActiveTab(tab);
    onTabChange?.(tab);
  };

  const togglePillarLock = (pillar: WorkshopPillarId) => {
    setLockedPillars((prev) => {
      const next = new Set(prev);
      if (next.has(pillar)) {
        next.delete(pillar);
      } else {
        next.add(pillar);
      }
      return next;
    });
  };

  const handleRollUnlocked = () => {
    onChangeScene((prev) => applySurpriseMix(prev, lockedPillars));
  };

  const activePillarMeta = PILLAR_TABS.find((p) => p.id === activeTab);
  const allLocked = lockedPillars.size >= PILLAR_TABS.length;

  return (
    <aside
      role="dialog"
      aria-label="Workshop"
      data-testid="workshop-drawer"
      className="fixed inset-y-0 right-0 z-30 w-full sm:w-[440px] max-w-full bg-slate-900/95 backdrop-blur-md border-l border-white/15 shadow-2xl text-slate-100 flex flex-col safe-area-inset"
    >
      {/* Header */}
      <div className="px-4 py-3 border-b border-white/10 flex items-center justify-between gap-2 shrink-0">
        <div className="min-w-0">
          <h2 className="font-display font-bold text-base tracking-wide text-white truncate">
            Workshop
          </h2>
          <p className="text-[11px] text-slate-400">
            Live preview · Instant updates
          </p>
        </div>

        <div className="flex items-center gap-1.5 shrink-0">
          <button
            type="button"
            data-testid="workshop-roll-unlocked"
            disabled={allLocked}
            title={
              allLocked
                ? 'Unlock at least one pillar to roll'
                : 'Randomize all unlocked pillars'
            }
            onClick={handleRollUnlocked}
            className="min-h-[38px] px-3 rounded-xl bg-slate-800 hover:bg-slate-700 disabled:opacity-40 border border-white/15 text-xs font-display font-bold text-amber-200 inline-flex items-center gap-1.5 cursor-pointer transition-colors"
          >
            <Dices className="w-4 h-4 shrink-0" />
            <span>Roll Unlocked</span>
          </button>

          <button
            type="button"
            data-testid="workshop-close"
            data-tv-autofocus="true"
            aria-label="Close Workshop"
            onClick={onClose}
            className="min-w-[38px] min-h-[38px] rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600/80 flex items-center justify-center cursor-pointer text-slate-200 shrink-0"
          >
            <X className="w-5 h-5" />
          </button>
        </div>
      </div>

      {/* 4-Pillar Tab Bar (+ optional Dev Lab) */}
      <div
        role="tablist"
        aria-label="Workshop pillars"
        className={`px-3 py-2 border-b border-white/10 grid gap-1 shrink-0 ${
          devMode ? 'grid-cols-5' : 'grid-cols-4'
        }`}
      >
        {PILLAR_TABS.map((pillar) => {
          const Icon = pillar.icon;
          const active = activeTab === pillar.id;
          const locked = lockedPillars.has(pillar.id);
          return (
            <button
              key={pillar.id}
              type="button"
              role="tab"
              aria-selected={active}
              data-testid={`workshop-tab-${pillar.id}`}
              onClick={() => selectTab(pillar.id)}
              className={`relative min-h-[42px] px-1.5 py-1.5 rounded-xl border text-[11px] font-display font-bold flex flex-col items-center justify-center gap-0.5 cursor-pointer transition-colors ${
                active
                  ? 'bg-[#FF5A0A] border-[#FF8547] text-white shadow'
                  : 'bg-slate-800/80 border-slate-700/90 text-slate-300 hover:bg-slate-700 hover:text-white'
              }`}
            >
              <Icon className="w-3.5 h-3.5 shrink-0" />
              <span className="leading-none truncate max-w-full">{pillar.label}</span>
              {locked && (
                <Lock
                  aria-label="Locked"
                  className={`w-2.5 h-2.5 absolute top-1 right-1 ${
                    active ? 'text-amber-100' : 'text-amber-400'
                  }`}
                />
              )}
            </button>
          );
        })}

        {devMode && (
          <button
            type="button"
            role="tab"
            aria-selected={activeTab === 'dev'}
            data-testid="workshop-tab-dev"
            onClick={() => selectTab('dev')}
            className={`min-h-[42px] px-1.5 py-1.5 rounded-xl border text-[11px] font-display font-bold flex flex-col items-center justify-center gap-0.5 cursor-pointer transition-colors ${
              activeTab === 'dev'
                ? 'bg-amber-600 border-amber-400 text-white shadow'
                : 'bg-slate-800/80 border-amber-500/35 text-amber-200 hover:bg-slate-700'
            }`}
          >
            <FlaskConical className="w-3.5 h-3.5 shrink-0" />
            <span className="leading-none">Dev</span>
          </button>
        )}
      </div>

      {/* Scrollable Active Pillar Content */}
      <div className="flex-1 min-h-0 overflow-y-auto px-4 py-4 space-y-4">
        {activePillarMeta && (
          <PillarHeader
            pillarId={activePillarMeta.id}
            title={activePillarMeta.title}
            subtitle={activePillarMeta.subtitle}
            locked={lockedPillars.has(activePillarMeta.id)}
            onRoll={() => onChangeScene((prev) => rollPillar(prev, activePillarMeta.id))}
            onToggleLock={() => togglePillarLock(activePillarMeta.id)}
          />
        )}

        {activeTab === 'stage' && (
          <StageLookSection activeScene={activeScene} onChangeScene={onChangeScene} />
        )}

        {activeTab === 'event' && (
          <EventFinaleSection activeScene={activeScene} onChangeScene={onChangeScene} />
        )}

        {activeTab === 'toybox' && (
          <ToyBoxSection
            activeScene={activeScene}
            currentSeed={currentSeed}
            savedPacks={savedPacks}
            activeCustomPackId={activeCustomPackId}
            onChangeScene={onChangeScene}
            onSelectSavedPack={onSelectSavedPack}
            onOpenGarage={onOpenGarage}
            onToggleSeedLock={onToggleSeedLock}
            onApplySeed={onApplySeed}
            onReplaySeed={onReplaySeed}
          />
        )}

        {activeTab === 'camera' && (
          <CameraDriveSection
            activeScene={activeScene}
            driveMode={driveMode}
            onChangeScene={onChangeScene}
            onSelectDriveMode={onSelectDriveMode}
          />
        )}

        {activeTab === 'dev' && devMode && (
          <DevLabSection
            activeScene={activeScene}
            onChangeScene={onChangeScene}
            onNudgePack={onNudgePack}
          />
        )}
      </div>

      {/* Sticky Footer with Live Mini Visual Card Preview & Save / Save As */}
      <SceneSaveBar
        activeScene={activeScene}
        isModified={isModified}
        onSaveScene={onSaveScene}
      />
    </aside>
  );
}
