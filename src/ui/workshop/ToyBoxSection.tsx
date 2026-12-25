import { Car, Gauge, Route, Volume2 } from 'lucide-react';
import { useState } from 'react';
import { resolveScene, SCENE_CATALOG, updateSceneToyBox } from '../../storage';
import type { SavedCarPack, Scene } from '../../types';
import { AudioSirensControl } from '../controls/AudioSirensControl';
import { CarCountStepper } from '../controls/CarCountStepper';
import { CustomTrackSliders } from '../controls/CustomTrackSliders';
import { FleetPicker } from '../controls/FleetPicker';
import { PhysicsStylePicker } from '../controls/PhysicsStylePicker';
import {
  applyCustomTrackPatch,
  applyPhysicsOverride,
  applyPhysicsProfileSelection,
  applySimSpeedChange,
  applyToyBoxKitSelection,
  applyTrackStyleSelection,
} from '../controls/scenePickerHelpers';
import { TrackStylePicker } from '../controls/TrackStylePicker';
import { SeedLockControl } from './SeedLockControl';

type ToyBoxSubTabId = 'track' | 'cars' | 'feel' | 'sound';

const TOYBOX_SUB_TABS: ReadonlyArray<{
  id: ToyBoxSubTabId;
  label: string;
  icon: typeof Route;
}> = [
  { id: 'track', label: 'Track', icon: Route },
  { id: 'cars', label: 'Cars', icon: Car },
  { id: 'feel', label: 'Feel', icon: Gauge },
  { id: 'sound', label: 'Sound', icon: Volume2 },
];

interface ToyBoxSectionProps {
  activeScene: Scene;
  currentSeed: number;
  savedPacks?: readonly SavedCarPack[];
  activeCustomPackId?: string | null;
  onChangeScene: (updater: (prev: Scene) => Scene) => void;
  onSelectSavedPack?: (pack: SavedCarPack) => void;
  onOpenGarage: (slotIndex?: number) => void;
  onToggleSeedLock: () => void;
  onApplySeed: (seed: number) => void;
  onReplaySeed: () => void;
}

export function ToyBoxSection({
  activeScene,
  currentSeed,
  savedPacks,
  activeCustomPackId,
  onChangeScene,
  onSelectSavedPack,
  onOpenGarage,
  onToggleSeedLock,
  onApplySeed,
  onReplaySeed,
}: ToyBoxSectionProps) {
  const [subTab, setSubTab] = useState<ToyBoxSubTabId>('track');
  const resolved = resolveScene(activeScene);
  const activeToyBoxId = typeof activeScene.toyBox === 'string' ? activeScene.toyBox : null;

  return (
    <div className="space-y-4">
      {/* Curated Toy Box Kits Quick-Picker */}
      <section className="space-y-1.5">
        <div className="flex items-center justify-between gap-2">
          <span className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
            Quick Toy Box Kit
          </span>
          {activeToyBoxId === null && (
            <span className="text-[10px] font-semibold text-amber-300">Customized</span>
          )}
        </div>
        <div className="flex flex-wrap items-center gap-1.5" role="group" aria-label="Toy Box Kits">
          {SCENE_CATALOG.toyBoxes.map((kit) => {
            const active = activeToyBoxId === kit.id;
            return (
              <button
                key={kit.id}
                type="button"
                data-testid={`studio-toybox-kit-${kit.id}`}
                aria-pressed={active}
                onClick={() => onChangeScene((prev) => applyToyBoxKitSelection(prev, kit.id))}
                className={`min-h-[34px] px-2.5 rounded-xl border text-[11px] font-display font-bold whitespace-nowrap shrink-0 cursor-pointer transition-colors ${
                  active
                    ? 'bg-[#FF5A0A] border-[#FF8547] text-white'
                    : 'bg-slate-800/80 border-slate-700 text-slate-300 hover:bg-slate-700 hover:text-white'
                }`}
              >
                {kit.name}
              </button>
            );
          })}
        </div>
      </section>

      {/* Sub-Section Segmented Control: Track · Cars · Feel · Sound */}
      <div
        role="tablist"
        aria-label="Toy Box sections"
        className="grid grid-cols-4 gap-1 p-1 rounded-xl bg-slate-950/80 border border-white/10"
      >
        {TOYBOX_SUB_TABS.map((tab) => {
          const Icon = tab.icon;
          const active = subTab === tab.id;
          return (
            <button
              key={tab.id}
              type="button"
              role="tab"
              aria-selected={active}
              data-testid={`workshop-toybox-tab-${tab.id}`}
              onClick={() => setSubTab(tab.id)}
              className={`min-h-[34px] rounded-lg text-[11px] font-display font-bold inline-flex items-center justify-center gap-1 cursor-pointer transition-colors ${
                active
                  ? 'bg-slate-800 text-white shadow-sm border border-white/15'
                  : 'text-slate-400 hover:text-slate-200 border border-transparent'
              }`}
            >
              <Icon className="w-3.5 h-3.5 shrink-0" />
              <span>{tab.label}</span>
            </button>
          );
        })}
      </div>

      {subTab === 'track' && (
        <div className="space-y-4">
          <section className="space-y-2">
            <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
              Track Style
            </div>
            <TrackStylePicker
              selectedStyleId={resolved.trackStyleId}
              selectedEventId={resolved.event.id}
              onSelectStyle={(styleId) =>
                onChangeScene((prev) => applyTrackStyleSelection(prev, styleId))
              }
            />
          </section>

          <section className="pt-3 border-t border-white/10">
            <CustomTrackSliders
              customTrack={resolved.customTrack}
              trackLanes={resolved.physics.trackLanes}
              preventFallOffTrack={resolved.physics.preventFallOffTrack}
              stageId={resolved.stage.id}
              eventId={resolved.event.id}
              showFeatureChips={resolved.trackStyleId === 'custom'}
              onChangeCustomTrack={(patch, forceCustom) =>
                onChangeScene((prev) => applyCustomTrackPatch(prev, patch, forceCustom))
              }
              onChangeLanes={(lanes) =>
                onChangeScene((prev) => applyPhysicsOverride(prev, { trackLanes: lanes }))
              }
              onChangeGuardrails={(safe) =>
                onChangeScene((prev) => applyPhysicsOverride(prev, { preventFallOffTrack: safe }))
              }
            />
          </section>

          <SeedLockControl
            currentSeed={currentSeed}
            lockedSeed={resolved.lockedSeed}
            onToggleLock={onToggleSeedLock}
            onApplySeed={onApplySeed}
            onReplaySeed={onReplaySeed}
          />
        </div>
      )}

      {subTab === 'cars' && (
        <div className="space-y-4">
          <section className="space-y-2">
            <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
              Car Pack
            </div>
            <FleetPicker
              selectedFleetId={resolved.fleetId}
              hasCustomSlots={resolved.customFleetSlots.length > 0}
              customSlotCount={resolved.customFleetSlots.length}
              savedPacks={savedPacks}
              activeCustomPackId={activeCustomPackId}
              onSelectFleet={(fleetId) =>
                onChangeScene((prev) => updateSceneToyBox(prev, { fleetId }))
              }
              onSelectSavedPack={onSelectSavedPack}
              onOpenGarage={() => onOpenGarage(0)}
            />
          </section>

          <CarCountStepper
            carCount={resolved.carCount}
            onChangeCarCount={(carCount) =>
              onChangeScene((prev) => updateSceneToyBox(prev, { carCount }))
            }
          />
        </div>
      )}

      {subTab === 'feel' && (
        <PhysicsStylePicker
          selectedProfileId={resolved.physicsProfileId}
          simSpeed={resolved.simSpeed}
          onSelectProfile={(profileId) =>
            onChangeScene((prev) => applyPhysicsProfileSelection(prev, profileId))
          }
          onChangeSimSpeed={(speed) =>
            onChangeScene((prev) => applySimSpeedChange(prev, speed))
          }
        />
      )}

      {subTab === 'sound' && (
        <AudioSirensControl
          activeScene={activeScene}
          onChangeScene={onChangeScene}
          showHeader={false}
        />
      )}
    </div>
  );
}
