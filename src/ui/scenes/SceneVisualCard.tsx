import {
  Camera,
  Infinity as InfinityIcon,
  LayoutGrid,
  Moon,
  Radio,
  Sun,
  Sunset,
  Waves,
} from 'lucide-react';
import { useMemo } from 'react';
import { fleetHasEmergencyVehicles, resolveFleetBaseRoster } from '../../entities/fleetPresets';
import {
  getEventMeta,
  getFinaleMeta,
  getStageMeta,
  resolveScene,
} from '../../storage';
import type { LightingMode, ResolvedScene, Scene } from '../../types';
import { resolveSceneThumbnailUrl } from './sceneThumbnails';

export interface SceneVisualCardProps {
  scene: Scene;
  active?: boolean;
  activeLabel?: string;
  size?: 'card' | 'compact' | 'mini';
  onSelect?: (scene: Scene) => void;
  testId?: string;
  topRightSlot?: React.ReactNode;
  footerActions?: React.ReactNode;
}

function getPaceLabel(simSpeed: number): string | null {
  if (Math.abs(simSpeed - 1.0) <= 0.04) return null;
  if (simSpeed <= 0.32) return '0.25× Toddler';
  if (simSpeed <= 0.62) return '0.5× Slow';
  if (simSpeed <= 0.87) return '0.75× Chill';
  if (simSpeed <= 1.37) return '1.25× Fast';
  return '1.5× Turbo';
}

function getFleetSwatches(resolved: ResolvedScene): string[] {
  if (resolved.fleetId === 'custom' && resolved.customFleetSlots.length > 0) {
    return resolved.customFleetSlots.slice(0, 6).map((slot) => slot.paintHex);
  }
  const cars = resolveFleetBaseRoster(resolved.fleetId);
  if (cars.length === 0) {
    return ['#EF4444', '#FACC15', '#3B82F6', '#22C55E'];
  }
  const unique: string[] = [];
  for (const car of cars) {
    if (!unique.includes(car.paintHex)) {
      unique.push(car.paintHex);
    }
    if (unique.length >= 6) break;
  }
  return unique;
}

function buildSkyBackdrop(lighting: LightingMode, skyHex: string, oceanHex: string): string {
  if (lighting === 'night') {
    return `linear-gradient(160deg, #070D1F 0%, #122147 52%, ${oceanHex} 100%)`;
  }
  if (lighting === 'sunset') {
    return `linear-gradient(160deg, #43173A 0%, #C2410C 48%, #F59E0B 82%, ${oceanHex} 100%)`;
  }
  return `linear-gradient(160deg, ${skyHex} 0%, #1D74C8 55%, ${oceanHex} 100%)`;
}

function FinaleEmblem({ finaleId, className }: { finaleId: string; className?: string }) {
  if (finaleId === 'water-splash') return <Waves className={className} aria-hidden="true" />;
  if (finaleId === 'photoshoot-stop') return <Camera className={className} aria-hidden="true" />;
  if (finaleId === 'shelf-slot') return <LayoutGrid className={className} aria-hidden="true" />;
  return <InfinityIcon className={className} aria-hidden="true" />;
}

function LightingIcon({ mode, className }: { mode: LightingMode; className?: string }) {
  if (mode === 'night') return <Moon className={className} aria-hidden="true" />;
  if (mode === 'sunset') return <Sunset className={className} aria-hidden="true" />;
  return <Sun className={className} aria-hidden="true" />;
}

function TrackSilhouette({
  topology,
  trackStyleId,
  trackColor,
  clearTrack,
}: {
  topology: ResolvedScene['topology'];
  trackStyleId: string;
  trackColor: string;
  clearTrack: boolean;
}) {
  const strokeOpacity = clearTrack ? 0.65 : 0.95;

  if (topology === 'circuit') {
    return (
      <svg
        viewBox="0 0 180 64"
        fill="none"
        className="w-full h-full"
        aria-hidden="true"
      >
        <path
          d="M28 46 C 14 46, 14 18, 38 18 L 132 18 C 162 18, 166 46, 138 46 L 94 46 C 82 46, 76 32, 62 32 C 48 32, 46 46, 28 46 Z"
          stroke={trackColor}
          strokeWidth="6"
          strokeOpacity={strokeOpacity}
          strokeLinecap="round"
          strokeLinejoin="round"
        />
        <path
          d="M28 46 C 14 46, 14 18, 38 18 L 132 18 C 162 18, 166 46, 138 46 L 94 46 C 82 46, 76 32, 62 32 C 48 32, 46 46, 28 46 Z"
          stroke="#FFFFFF"
          strokeWidth="1.2"
          strokeOpacity="0.45"
          strokeDasharray="6 6"
        />
      </svg>
    );
  }

  if (topology === 'endless') {
    return (
      <svg
        viewBox="0 0 180 64"
        fill="none"
        className="w-full h-full"
        aria-hidden="true"
      >
        <path
          d="M8 44 Q 34 22, 62 36 T 118 28 T 172 22"
          stroke={trackColor}
          strokeWidth="6"
          strokeOpacity={strokeOpacity}
          strokeLinecap="round"
        />
        <path
          d="M150 18 L 172 22 L 154 34"
          stroke={trackColor}
          strokeWidth="3.5"
          strokeOpacity={strokeOpacity}
          strokeLinecap="round"
          strokeLinejoin="round"
        />
      </svg>
    );
  }

  const hasLoop = trackStyleId === 'stunts' || trackStyleId === 'mixed';
  const isHillJump = trackStyleId === 'hill-jumps';

  return (
    <svg
      viewBox="0 0 180 64"
      fill="none"
      className="w-full h-full"
      aria-hidden="true"
    >
      {hasLoop ? (
        <>
          <path
            d="M8 46 L 54 46 C 68 46, 78 36, 78 24 C 78 12, 62 10, 58 22 C 54 34, 68 46, 86 46 L 122 46 Q 146 46, 168 30"
            stroke={trackColor}
            strokeWidth="6"
            strokeOpacity={strokeOpacity}
            strokeLinecap="round"
            strokeLinejoin="round"
          />
          <path
            d="M8 46 L 54 46 C 68 46, 78 36, 78 24 C 78 12, 62 10, 58 22 C 54 34, 68 46, 86 46 L 122 46 Q 146 46, 168 30"
            stroke="#FFFFFF"
            strokeWidth="1.2"
            strokeOpacity="0.45"
            strokeDasharray="5 6"
          />
        </>
      ) : isHillJump ? (
        <path
          d="M8 48 Q 38 14, 68 42 Q 90 56, 114 26 M 132 24 Q 152 38, 172 44"
          stroke={trackColor}
          strokeWidth="6"
          strokeOpacity={strokeOpacity}
          strokeLinecap="round"
        />
      ) : (
        <path
          d="M8 18 C 36 18, 44 48, 76 46 C 104 44, 116 24, 144 34 L 172 46"
          stroke={trackColor}
          strokeWidth="6"
          strokeOpacity={strokeOpacity}
          strokeLinecap="round"
        />
      )}
    </svg>
  );
}

export function SceneVisualCard({
  scene,
  active = false,
  activeLabel = 'Playing',
  size = 'card',
  onSelect,
  testId,
  topRightSlot,
  footerActions,
}: SceneVisualCardProps) {
  const resolved = useMemo(() => resolveScene(scene), [scene]);
  const thumbnailUrl = useMemo(() => resolveSceneThumbnailUrl(scene), [scene]);
  const swatches = useMemo(() => getFleetSwatches(resolved), [resolved]);
  const hasEmergency = useMemo(
    () =>
      resolved.emergencyLightsEnabled &&
      fleetHasEmergencyVehicles(resolved.fleetId, resolved.customFleetSlots),
    [resolved.emergencyLightsEnabled, resolved.fleetId, resolved.customFleetSlots],
  );

  const stageName = getStageMeta(resolved.stage.id)?.name ?? resolved.stage.id;
  const eventName = getEventMeta(resolved.event.id)?.name ?? resolved.event.id;
  const finaleName = getFinaleMeta(resolved.finale.id)?.name ?? resolved.finale.id;
  const paceLabel = getPaceLabel(resolved.simSpeed);
  const trackColor =
    typeof resolved.track.trackConfig.trackColor === 'string'
      ? resolved.track.trackConfig.trackColor
      : '#FF5A0A';
  const clearTrack = resolved.track.trackConfig.clearTrack === true;
  const skyBg = buildSkyBackdrop(
    resolved.lightingMode,
    resolved.visuals.skyColor || '#38BDF8',
    resolved.visuals.surfaceColor || '#0369A1',
  );

  if (size === 'mini') {
    return (
      <div
        data-testid={testId}
        className="flex items-center gap-2.5 rounded-xl border border-white/15 bg-slate-900/90 p-2 min-w-0"
      >
        <div
          className="relative w-16 h-11 rounded-lg overflow-hidden shrink-0 border border-white/15"
          style={thumbnailUrl ? undefined : { background: skyBg }}
        >
          {thumbnailUrl ? (
            <img
              src={thumbnailUrl}
              alt=""
              loading="lazy"
              className="absolute inset-0 w-full h-full object-cover"
            />
          ) : (
            <div className="absolute inset-0 px-1 py-1">
              <TrackSilhouette
                topology={resolved.topology}
                trackStyleId={resolved.track.style}
                trackColor={trackColor}
                clearTrack={clearTrack}
              />
            </div>
          )}
          {hasEmergency && (
            <div className="absolute top-1 right-1 flex items-center gap-0.5" aria-hidden="true">
              <span className="w-1.5 h-1.5 rounded-full bg-red-500 shadow-[0_0_6px_#EF4444]" />
              <span className="w-1.5 h-1.5 rounded-full bg-sky-400 shadow-[0_0_6px_#38BDF8]" />
            </div>
          )}
        </div>
        <div className="min-w-0 flex-1">
          <div className="font-display font-bold text-xs text-white truncate">{resolved.name}</div>
          <div className="text-[11px] text-slate-300 truncate">
            {eventName} · {finaleName} · {resolved.carCount} cars
          </div>
        </div>
      </div>
    );
  }

  const bannerHeight = size === 'compact' ? 'h-20' : 'h-28 sm:h-32';
  const isInteractive = Boolean(onSelect);

  const cardBody = (
    <>
      {/* Real rendered 3D race snapshot with procedural illustration fallback */}
      <div
        className={`relative w-full ${bannerHeight} overflow-hidden`}
        style={thumbnailUrl ? undefined : { background: skyBg }}
      >
        {thumbnailUrl ? (
          <>
            <img
              src={thumbnailUrl}
              alt=""
              loading="lazy"
              className="absolute inset-0 w-full h-full object-cover"
            />
            <div
              className="absolute inset-x-0 top-0 h-1/2 pointer-events-none"
              style={{ background: 'linear-gradient(to bottom, rgba(2,6,23,0.48), transparent)' }}
            />
            <div
              className="absolute inset-x-0 bottom-0 h-1/2 pointer-events-none"
              style={{ background: 'linear-gradient(to top, rgba(2,6,23,0.72), transparent)' }}
            />
          </>
        ) : (
          <>
            {/* Subtle atmospheric horizon glow */}
            <div
              className="absolute inset-x-0 bottom-0 h-1/2 pointer-events-none"
              style={{
                background:
                  resolved.lightingMode === 'night'
                    ? 'linear-gradient(to top, rgba(2,6,23,0.88), transparent)'
                    : 'linear-gradient(to top, rgba(15,23,42,0.72), transparent)',
              }}
            />

            {/* Stylized track silhouette */}
            <div className="absolute inset-x-3 inset-y-2 pointer-events-none">
              <TrackSilhouette
                topology={resolved.topology}
                trackStyleId={resolved.track.style}
                trackColor={trackColor}
                clearTrack={clearTrack}
              />
            </div>
          </>
        )}

        {/* Top-left: Lighting + Finale emblem */}
        <div className="absolute top-2 left-2.5 flex items-center gap-1.5 text-[11px] font-semibold text-white/95 drop-shadow">
          <span className="inline-flex items-center justify-center w-6 h-6 rounded-lg bg-slate-950/55 backdrop-blur-sm border border-white/15">
            <LightingIcon mode={resolved.lightingMode} className="w-3.5 h-3.5 text-amber-200" />
          </span>
          <span
            className="inline-flex items-center justify-center w-6 h-6 rounded-lg bg-slate-950/55 backdrop-blur-sm border border-white/15"
            title={finaleName}
          >
            <FinaleEmblem finaleId={resolved.finale.id} className="w-3.5 h-3.5 text-sky-200" />
          </span>
          {paceLabel && (
            <span className="px-2 py-0.5 rounded-md bg-slate-950/70 backdrop-blur-sm border border-white/15 font-telemetry text-[10px] font-bold text-amber-200">
              {paceLabel}
            </span>
          )}
          {(resolved.autoVariety || resolved.id === 'builtin-everything-random') && (
            <span className="px-2 py-0.5 rounded-md bg-pink-500/85 backdrop-blur-sm border border-white/20 font-display text-[10px] font-bold uppercase tracking-wider text-white shadow">
              Random
            </span>
          )}
        </div>

        {/* Top-right: Active indicator or custom slot */}
        <div className="absolute top-2 right-2.5 flex items-center gap-1.5">
          {active && (
            <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-[#FF5A0A] text-[10px] font-display font-bold text-white shadow">
              <Radio className="w-3 h-3" aria-hidden="true" />
              <span>{activeLabel}</span>
            </span>
          )}
          {topRightSlot}
        </div>

        {/* Bottom-left: Fleet color swatches + red/blue emergency indicator */}
        <div className="absolute bottom-2 left-2.5 right-2.5 flex items-center justify-between gap-2">
          <div className="flex items-center gap-1.5">
            <div className="flex items-center -space-x-1" aria-hidden="true">
              {swatches.map((hex, index) => (
                <span
                  key={`${resolved.id}-sw-${index}`}
                  className="w-4 h-4 rounded-full border border-white/60 shadow-sm"
                  style={{ backgroundColor: hex }}
                />
              ))}
            </div>
            {hasEmergency && (
              <span
                className="inline-flex items-center gap-0.5 px-1.5 py-0.5 rounded bg-slate-950/70 border border-white/15"
                title="Emergency lights active"
              >
                <span className="w-2 h-2 rounded-full bg-red-500 shadow-[0_0_6px_#EF4444]" />
                <span className="w-2 h-2 rounded-full bg-sky-400 shadow-[0_0_6px_#38BDF8]" />
              </span>
            )}
          </div>

          <span className="font-telemetry tabular-nums text-[11px] font-bold text-white drop-shadow">
            {resolved.carCount} {resolved.carCount === 1 ? 'car' : 'cars'}
          </span>
        </div>
      </div>

      {/* Text & unboxed metadata footer */}
      <div className={size === 'compact' ? 'p-3 space-y-1' : 'p-3.5 space-y-1.5'}>
        <div className="flex items-baseline justify-between gap-2">
          <h3
            className={`font-display font-bold text-white leading-snug line-clamp-1 ${
              size === 'compact' ? 'text-sm' : 'text-base'
            }`}
          >
            {resolved.name}
          </h3>
          {!resolved.builtIn && (
            <span className="text-[10px] font-display font-bold uppercase tracking-wider text-sky-300 shrink-0">
              Saved
            </span>
          )}
        </div>

        <p className="text-xs text-slate-300 leading-snug truncate">
          {resolved.autoVariety || resolved.id === 'builtin-everything-random'
            ? 'All Fragments Random · Changes Every Race'
            : `${stageName} · ${eventName} · ${finaleName}`}
        </p>

        {size === 'card' && resolved.description && (
          <p className="text-[11px] text-slate-400 leading-snug line-clamp-1">
            {resolved.description}
          </p>
        )}
      </div>
    </>
  );

  if (isInteractive && !footerActions) {
    return (
      <button
        type="button"
        data-testid={testId ?? `scene-card-${resolved.id}`}
        aria-pressed={active}
        onClick={() => onSelect?.(scene)}
        className={`group w-full rounded-2xl border overflow-hidden text-left bg-slate-900/90 transition-all active:scale-[0.98] cursor-pointer focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-sky-400 ${
          active
            ? 'border-[#FF5A0A] ring-2 ring-[#FF5A0A]/80 shadow-xl shadow-[#FF5A0A]/20'
            : 'border-white/15 hover:border-white/35 hover:bg-slate-800/90'
        }`}
      >
        {cardBody}
      </button>
    );
  }

  return (
    <article
      data-testid={testId ?? `scene-card-${resolved.id}`}
      className={`group w-full rounded-2xl border overflow-hidden bg-slate-900/90 flex flex-col justify-between transition-all ${
        active
          ? 'border-[#FF5A0A] ring-2 ring-[#FF5A0A]/80 shadow-xl shadow-[#FF5A0A]/20'
          : 'border-white/15 hover:border-white/35'
      }`}
    >
      {isInteractive ? (
        <button
          type="button"
          aria-pressed={active}
          aria-label={`Play ${resolved.name}`}
          onClick={() => onSelect?.(scene)}
          className="w-full text-left cursor-pointer focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-sky-400"
        >
          {cardBody}
        </button>
      ) : (
        <div>{cardBody}</div>
      )}

      {footerActions && (
        <div className="px-3.5 pb-3 pt-2 border-t border-white/10 flex items-center justify-between gap-2">
          {footerActions}
        </div>
      )}
    </article>
  );
}
