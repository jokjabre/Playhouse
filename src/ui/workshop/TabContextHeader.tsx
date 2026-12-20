import { ChevronRight } from 'lucide-react';
import { FLEET_PRESETS } from '../../entities';
import {
  BUILTIN_SECTION_PRESETS,
  COURSE_PRESETS,
  mergePhysicsSections,
  physicsSectionEquals,
} from '../../storage';
import type { ShowPreset } from '../../types';
import { findActivePhysicsPreset } from '../controls/PhysicsStylePicker';
import type { LineupRowId } from '../lineup/NowPlayingTab';
import type { WorkshopTabId } from './WorkshopDrawer';

export interface TabContextHeaderProps {
  tabId: WorkshopTabId;
  activeShow: ShowPreset;
  onOpenLineupRow: (rowId: LineupRowId) => void;
}

interface ContextEntry {
  rowId: LineupRowId;
  label: string;
  getValue: (show: ShowPreset) => string;
}

function getFleetName(fleetId: ShowPreset['fleetId']): string {
  if (fleetId === 'custom') return 'Custom Pack';
  return FLEET_PRESETS.find((fleet) => fleet.id === fleetId)?.name ?? fleetId;
}

function getVisualThemeName(show: ShowPreset): string {
  const match = BUILTIN_SECTION_PRESETS.visuals.find((preset) => {
    const merged = mergePhysicsSections(show.physics, preset.values, ['visuals']);
    return physicsSectionEquals(show.physics, merged, 'visuals');
  });
  return match?.name ?? 'Custom';
}

const TAB_CONTEXT_MAP: Partial<Record<WorkshopTabId, ContextEntry>> = {
  track: {
    rowId: 'track',
    label: 'Track style',
    getValue: (show) =>
      COURSE_PRESETS.find((course) => course.id === show.trackStyleId)?.name ?? show.trackStyleId,
  },
  cars: {
    rowId: 'fleet',
    label: 'Car pack',
    getValue: (show) => `${getFleetName(show.fleetId)} · ${show.carCount}`,
  },
  physics: {
    rowId: 'feel',
    label: 'Physics',
    getValue: (show) => findActivePhysicsPreset(show.physics)?.name ?? 'Custom',
  },
  look: {
    rowId: 'look',
    label: 'Visual theme',
    getValue: getVisualThemeName,
  },
};

export function TabContextHeader({
  tabId,
  activeShow,
  onOpenLineupRow,
}: TabContextHeaderProps) {
  const entry = TAB_CONTEXT_MAP[tabId];
  if (!entry) return null;

  const value = entry.getValue(activeShow);

  return (
    <button
      type="button"
      data-testid={`workshop-context-${tabId}`}
      onClick={() => onOpenLineupRow(entry.rowId)}
      className="w-full min-h-[38px] mb-4 px-3 py-2 rounded-xl bg-slate-800/75 hover:bg-slate-800 border border-white/10 text-left flex items-center justify-between gap-2 cursor-pointer transition-colors"
    >
      <span className="text-xs text-slate-300 truncate min-w-0">
        <span>{entry.label}: </span>
        <span className="font-semibold text-white">{value}</span>
      </span>
      <span className="inline-flex items-center gap-0.5 text-[11px] font-display font-bold text-[#FF9B6A] shrink-0">
        <span>Change</span>
        <ChevronRight className="w-3.5 h-3.5" aria-hidden="true" />
      </span>
    </button>
  );
}
