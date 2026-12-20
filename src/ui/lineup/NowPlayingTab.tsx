import { Dices, Wrench } from 'lucide-react';
import { useState } from 'react';
import { FLEET_PRESETS } from '../../entities';
import {
  applyLightingModeTheme,
  BUILTIN_SECTION_PRESETS,
  COURSE_PRESETS,
  DEFAULT_PHYSICS_CONFIG,
  getFinishTypeMeta,
  getLocationMeta,
  getRaceTypeMeta,
  mergePhysicsSections,
  physicsSectionEquals,
} from '../../storage';
import type { DriveMode, LightingMode, ShowPreset, SirenMode, SoundPackId } from '../../types';
import { AudioSirensControl } from '../controls/AudioSirensControl';
import { CarCountStepper } from '../controls/CarCountStepper';
import { DriveModePicker } from '../controls/DriveModePicker';
import { FinishTypePicker } from '../controls/FinishTypePicker';
import { FleetPicker } from '../controls/FleetPicker';
import { LocationPicker } from '../controls/LocationPicker';
import {
  findActivePhysicsPreset,
  PhysicsStylePicker,
} from '../controls/PhysicsStylePicker';
import { RaceTypePicker } from '../controls/RaceTypePicker';
import {
  applyTrackStyleSelection,
  resolveCurrentFinishTypeId,
  resolveCurrentLocationId,
  resolveCurrentRaceTypeId,
} from '../controls/scenePickerHelpers';
import { TimeOfDayPicker } from '../controls/TimeOfDayPicker';
import { TrackStylePicker } from '../controls/TrackStylePicker';
import {
  buildDefaultVisualsPatch,
  VisualThemePicker,
  type VisualsPatch,
} from '../controls/VisualThemePicker';
import type { WorkshopTabId } from '../workshop/WorkshopDrawer';
import { LineupRow } from './LineupRow';
import { applySurpriseMix } from './surpriseMix';

export type LineupRowId =
  | 'location'
  | 'race'
  | 'finish'
  | 'track'
  | 'fleet'
  | 'drive'
  | 'time'
  | 'look'
  | 'sound'
  | 'feel';

export interface NowPlayingTabProps {
  activeShow: ShowPreset;
  driveMode: DriveMode;
  useCustomPlayerCar: boolean;
  activeRow?: LineupRowId | null;
  initialRow?: LineupRowId | null;
  onSelectRow?: (row: LineupRowId | null) => void;
  onChangeShow: (updater: (prev: ShowPreset) => ShowPreset) => void;
  onShuffleTrack: () => void;
  onSelectDriveMode: (nextMode: DriveMode) => void;
  onToggleUseCustomPlayerCar: (value: boolean) => void;
  onOpenGarage: () => void;
  onEditInWorkshop: (tab: WorkshopTabId) => void;
}

const DRIVE_LABELS: Record<DriveMode, string> = {
  auto: 'Auto',
  simple: 'Simple',
  expert: 'Expert',
};

const LIGHTING_LABELS: Record<LightingMode, string> = {
  day: 'Day',
  sunset: 'Sunset',
  night: 'Night',
};

const SOUND_PACK_LABELS: Record<SoundPackId, string> = {
  'plastic-toy': 'Plastic Toy',
  'diecast-metal': 'Die-Cast Metal',
  'real-cars': 'Real Cars',
};

const SIREN_LABELS: Record<SirenMode, string> = {
  off: 'Off',
  smart: 'Smart',
  continuous: 'Always',
};

function findActiveVisualThemeName(show: ShowPreset): string {
  const match = BUILTIN_SECTION_PRESETS.visuals.find((preset) => {
    const merged = mergePhysicsSections(show.physics, preset.values, ['visuals']);
    return physicsSectionEquals(show.physics, merged, 'visuals');
  });
  return match?.name ?? 'Custom';
}

function getFleetLabel(fleetId: ShowPreset['fleetId']): string {
  if (fleetId === 'custom') return 'Custom Pack';
  return FLEET_PRESETS.find((fleet) => fleet.id === fleetId)?.name ?? fleetId;
}

export function NowPlayingTab({
  activeShow,
  driveMode,
  useCustomPlayerCar,
  activeRow,
  initialRow = null,
  onSelectRow,
  onChangeShow,
  onShuffleTrack,
  onSelectDriveMode,
  onToggleUseCustomPlayerCar,
  onOpenGarage,
  onEditInWorkshop,
}: NowPlayingTabProps) {
  const [internalOpenRow, setInternalOpenRow] = useState<LineupRowId | null>(initialRow);
  const isControlled = activeRow !== undefined;
  const openRow = isControlled ? activeRow : internalOpenRow;

  const handleToggleRow = (id: LineupRowId) => {
    const next = openRow === id ? null : id;
    if (!isControlled) {
      setInternalOpenRow(next);
    }
    onSelectRow?.(next);
  };

  const handleSurpriseMix = () => {
    onChangeShow((prev) => applySurpriseMix(prev));
    onShuffleTrack();
  };

  const applyVisualsPatch = (patch: VisualsPatch) => {
    onChangeShow((prev) => {
      const nextPhysics = { ...prev.physics, ...patch };
      return {
        ...prev,
        lightingMode: nextPhysics.lightingMode,
        physics: nextPhysics,
      };
    });
  };

  const currentLocationId = resolveCurrentLocationId(activeShow);
  const currentRaceTypeId = resolveCurrentRaceTypeId(activeShow);
  const currentFinishTypeId = resolveCurrentFinishTypeId(activeShow);

  const locationSummary = getLocationMeta(currentLocationId)?.name ?? currentLocationId;
  const raceSummary = getRaceTypeMeta(currentRaceTypeId)?.name ?? currentRaceTypeId;
  const finishSummary = getFinishTypeMeta(currentFinishTypeId)?.name ?? currentFinishTypeId;
  const trackSummary =
    COURSE_PRESETS.find((course) => course.id === activeShow.trackStyleId)?.name ??
    activeShow.trackStyleId;
  const fleetSummary = `${getFleetLabel(activeShow.fleetId)} · ${activeShow.carCount}`;
  const driveSummary = `${DRIVE_LABELS[driveMode]}${useCustomPlayerCar ? ' · My car' : ''}`;
  const timeSummary = LIGHTING_LABELS[activeShow.lightingMode];
  const lookSummary = findActiveVisualThemeName(activeShow);
  const soundPackId: SoundPackId = activeShow.soundPack ?? 'plastic-toy';
  const soundSummary = `${SOUND_PACK_LABELS[soundPackId]} · Siren ${SIREN_LABELS[activeShow.sirenMode]}`;
  const feelSummary = findActivePhysicsPreset(activeShow.physics)?.name ?? 'Custom';

  return (
    <div className="space-y-3">
      {/* Top Action: Surprise Mix */}
      <button
        type="button"
        data-testid="lineup-surprise-mix"
        onClick={handleSurpriseMix}
        className="w-full min-h-[44px] rounded-xl bg-[#FF5A0A]/20 hover:bg-[#FF5A0A]/30 border border-[#FF5A0A]/70 text-xs font-display font-bold text-[#FF9B6A] hover:text-white flex items-center justify-center gap-2 cursor-pointer transition-colors"
      >
        <Dices className="w-4 h-4 shrink-0" />
        <span>Surprise Mix</span>
      </button>

      {/* Grouped Accordion Rows (one open at a time) */}
      <div className="space-y-4">
        {/* Group 1: Setup */}
        <section className="space-y-2">
          <h3 className="px-1 text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
            Setup
          </h3>
          <div className="space-y-2">
            <LineupRow
              id="location"
              label="Location"
              summary={locationSummary}
              open={openRow === 'location'}
              onToggle={() => handleToggleRow('location')}
            >
              <LocationPicker
                activeShow={activeShow}
                onChangeShow={onChangeShow}
                showHeader={false}
              />
            </LineupRow>

            <LineupRow
              id="race"
              label="Event"
              summary={raceSummary}
              open={openRow === 'race'}
              onToggle={() => handleToggleRow('race')}
            >
              <RaceTypePicker
                activeShow={activeShow}
                onChangeShow={onChangeShow}
                showHeader={false}
              />
            </LineupRow>

            <LineupRow
              id="track"
              label="Track"
              summary={trackSummary}
              open={openRow === 'track'}
              onToggle={() => handleToggleRow('track')}
              onEdit={() => onEditInWorkshop('track')}
              editLabel="Edit Track in Workshop"
            >
              <div className="space-y-2">
                <TrackStylePicker
                  selectedStyleId={activeShow.trackStyleId}
                  onSelectStyle={(styleId) =>
                    onChangeShow((prev) => applyTrackStyleSelection(prev, styleId))
                  }
                />
                {activeShow.trackStyleId === 'custom' && (
                  <p className="text-[11px] text-slate-400 leading-snug">
                    Fine-tune custom track sliders with the edit button above (Workshop → Track).
                  </p>
                )}
              </div>
            </LineupRow>

            <LineupRow
              id="finish"
              label="Finish"
              summary={finishSummary}
              open={openRow === 'finish'}
              onToggle={() => handleToggleRow('finish')}
            >
              <FinishTypePicker
                activeShow={activeShow}
                onChangeShow={onChangeShow}
                showHeader={false}
              />
            </LineupRow>
          </div>
        </section>

        {/* Group 2: Cars */}
        <section className="space-y-2">
          <h3 className="px-1 text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
            Cars
          </h3>
          <div className="space-y-2">
            <LineupRow
              id="fleet"
              label="Fleet"
              summary={fleetSummary}
              open={openRow === 'fleet'}
              onToggle={() => handleToggleRow('fleet')}
              onEdit={() => onEditInWorkshop('cars')}
              editLabel="Edit Cars in Workshop"
            >
              <div className="space-y-3">
                <CarCountStepper
                  carCount={activeShow.carCount}
                  onChangeCarCount={(carCount) => onChangeShow((prev) => ({ ...prev, carCount }))}
                />
                <FleetPicker
                  selectedFleet={activeShow.fleetId}
                  hasCustomSlots={activeShow.customFleetSlots.length > 0}
                  customSlotCount={activeShow.customFleetSlots.length}
                  onSelectFleet={(fleetId) => onChangeShow((prev) => ({ ...prev, fleetId }))}
                  onOpenPackBuilder={() => onEditInWorkshop('cars')}
                />
              </div>
            </LineupRow>

            <LineupRow
              id="drive"
              label="Drive"
              summary={driveSummary}
              open={openRow === 'drive'}
              onToggle={() => handleToggleRow('drive')}
            >
              <div className="space-y-3">
                <DriveModePicker driveMode={driveMode} onSelectDriveMode={onSelectDriveMode} />

                <div className="flex items-center justify-between gap-2 rounded-xl border border-slate-700/80 bg-slate-800/60 px-3 py-2.5">
                  <div className="min-w-0 pr-2">
                    <div className="text-xs font-semibold text-white">Use my car</div>
                    <p className="text-[11px] text-slate-400 leading-snug">
                      Include your Garage car in the scene.
                    </p>
                  </div>
                  <button
                    type="button"
                    role="switch"
                    data-testid="lineup-use-custom-car-toggle"
                    aria-label="Use my car"
                    aria-checked={useCustomPlayerCar}
                    onClick={() => onToggleUseCustomPlayerCar(!useCustomPlayerCar)}
                    className={`relative inline-flex h-6 w-11 shrink-0 items-center rounded-full transition-colors focus:outline-none focus:ring-2 focus:ring-[#FF5A0A] cursor-pointer ${
                      useCustomPlayerCar ? 'bg-[#FF5A0A]' : 'bg-slate-700'
                    }`}
                  >
                    <span
                      className={`inline-block h-4 w-4 transform rounded-full bg-white transition-transform ${
                        useCustomPlayerCar ? 'translate-x-6' : 'translate-x-1'
                      }`}
                    />
                  </button>
                </div>

                <button
                  type="button"
                  data-testid="lineup-drive-customize"
                  onClick={onOpenGarage}
                  className="min-h-[36px] inline-flex items-center gap-1.5 text-xs font-display font-bold text-amber-300 hover:text-amber-200 cursor-pointer"
                >
                  <Wrench className="w-3.5 h-3.5 shrink-0" />
                  <span>Customize in Garage</span>
                </button>
              </div>
            </LineupRow>
          </div>
        </section>

        {/* Group 3: Visuals & Physics */}
        <section className="space-y-2">
          <h3 className="px-1 text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
            Visuals &amp; Physics
          </h3>
          <div className="space-y-2">
            <LineupRow
              id="time"
              label="Time of Day"
              summary={timeSummary}
              open={openRow === 'time'}
              onToggle={() => handleToggleRow('time')}
            >
              <TimeOfDayPicker
                lightingMode={activeShow.lightingMode}
                onSelectLighting={(mode) =>
                  onChangeShow((prev) => applyLightingModeTheme(prev, mode))
                }
              />
            </LineupRow>

            <LineupRow
              id="look"
              label="Look"
              summary={lookSummary}
              open={openRow === 'look'}
              onToggle={() => handleToggleRow('look')}
              onEdit={() => onEditInWorkshop('look')}
              editLabel="Edit Look in Workshop"
            >
              <VisualThemePicker
                values={activeShow.physics}
                showHeader={false}
                onSelectTheme={applyVisualsPatch}
                onReset={() => applyVisualsPatch(buildDefaultVisualsPatch(DEFAULT_PHYSICS_CONFIG))}
              />
            </LineupRow>

            <LineupRow
              id="sound"
              label="Sound"
              summary={soundSummary}
              open={openRow === 'sound'}
              onToggle={() => handleToggleRow('sound')}
            >
              <AudioSirensControl
                activeShow={activeShow}
                onChangeShow={onChangeShow}
                showHeader={false}
              />
            </LineupRow>

            <LineupRow
              id="feel"
              label="Physics"
              summary={feelSummary}
              open={openRow === 'feel'}
              onToggle={() => handleToggleRow('feel')}
              onEdit={() => onEditInWorkshop('physics')}
              editLabel="Edit Physics in Workshop"
            >
              <PhysicsStylePicker
                activeShow={activeShow}
                onChangeShow={onChangeShow}
                showHeader={false}
              />
            </LineupRow>
          </div>
        </section>
      </div>
    </div>
  );
}
