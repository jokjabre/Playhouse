import { Sparkles } from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import { SCENE_CATALOG } from '../../storage';

const TRACK_COLOR_SWATCHES: ReadonlyArray<{ hex: string; name: string }> = [
  { hex: '#E87A3E', name: 'Tangerine' },
  { hex: '#FF5A0A', name: 'Hot Flame' },
  { hex: '#22C7E8', name: 'Crystal Cyan' },
  { hex: '#EC4899', name: 'Hot Pink' },
  { hex: '#84CC16', name: 'Neon Lime' },
  { hex: '#FACC15', name: 'Sunny Gold' },
  { hex: '#8B5CF6', name: 'Violet' },
  { hex: '#E2E8F0', name: 'Ice Clear' },
];

const COLOR_DEBOUNCE_MS = 120;

interface VisualThemePickerProps {
  selectedLookThemeId: string;
  trackColorHex: string;
  onSelectLookTheme: (lookThemeId: string) => void;
  onChangeTrackColor: (hex: string) => void;
}

export function VisualThemePicker({
  selectedLookThemeId,
  trackColorHex,
  onSelectLookTheme,
  onChangeTrackColor,
}: VisualThemePickerProps) {
  const [previewHex, setPreviewHex] = useState<string | null>(null);
  const timerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const pendingHexRef = useRef<string | null>(null);
  const onChangeRef = useRef(onChangeTrackColor);
  onChangeRef.current = onChangeTrackColor;

  useEffect(() => {
    return () => {
      if (timerRef.current !== null) {
        clearTimeout(timerRef.current);
      }
    };
  }, []);

  const flushColor = () => {
    if (timerRef.current !== null) {
      clearTimeout(timerRef.current);
      timerRef.current = null;
    }
    if (pendingHexRef.current !== null) {
      const hex = pendingHexRef.current;
      pendingHexRef.current = null;
      setPreviewHex(null);
      onChangeRef.current(hex);
    }
  };

  const scheduleColor = (rawHex: string) => {
    const hex = rawHex.toUpperCase();
    pendingHexRef.current = hex;
    setPreviewHex(hex);
    if (timerRef.current !== null) {
      clearTimeout(timerRef.current);
    }
    timerRef.current = setTimeout(flushColor, COLOR_DEBOUNCE_MS);
  };

  const applyImmediate = (rawHex: string) => {
    if (timerRef.current !== null) {
      clearTimeout(timerRef.current);
      timerRef.current = null;
    }
    pendingHexRef.current = null;
    setPreviewHex(null);
    onChangeRef.current(rawHex.toUpperCase());
  };

  const currentHex = (previewHex ?? trackColorHex).toUpperCase();

  return (
    <div className="space-y-3.5">
      {/* 7 Curated Look Themes */}
      <div className="space-y-1.5">
        <div className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
          Look Theme
        </div>
        <div className="grid grid-cols-2 gap-1.5" role="group" aria-label="Look Theme">
          {SCENE_CATALOG.lookThemes.map((theme) => {
            const active = selectedLookThemeId === theme.id;
            const sky = theme.values.visualSkyColor ?? '#9CD0F5';
            const track = theme.values.visualTrackColor ?? '#FF5A0A';
            return (
              <button
                key={theme.id}
                type="button"
                data-testid={`studio-look-${theme.id}`}
                aria-pressed={active}
                onClick={() => {
                  if (timerRef.current !== null) {
                    clearTimeout(timerRef.current);
                    timerRef.current = null;
                  }
                  pendingHexRef.current = null;
                  setPreviewHex(null);
                  onSelectLookTheme(theme.id);
                }}
                className={`min-h-[44px] px-2.5 py-2 rounded-xl border text-left cursor-pointer transition-colors flex items-center justify-between gap-2 ${
                  active
                    ? 'bg-[#FF5A0A]/20 border-[#FF5A0A] text-white shadow-sm'
                    : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                }`}
              >
                <div className="min-w-0">
                  <div className="font-display font-bold text-[11px] leading-tight">{theme.name}</div>
                  {theme.clearTrack && (
                    <div className="inline-flex items-center gap-0.5 text-[10px] text-sky-300 font-semibold">
                      <Sparkles className="w-2.5 h-2.5 shrink-0" />
                      <span>Clear Track</span>
                    </div>
                  )}
                </div>
                <div className="flex items-center gap-1 shrink-0" aria-hidden="true">
                  <span
                    className="w-3.5 h-3.5 rounded-full border border-white/30"
                    style={{ backgroundColor: sky }}
                  />
                  <span
                    className="w-3.5 h-3.5 rounded-full border border-white/30"
                    style={{ backgroundColor: track }}
                  />
                </div>
              </button>
            );
          })}
        </div>
      </div>

      {/* Track Plastic Color Swatch */}
      <div className="space-y-1.5">
        <div className="flex items-center justify-between gap-2">
          <span className="text-[10px] font-display font-bold uppercase tracking-wider text-slate-400">
            Track Color
          </span>
          <label className="flex items-center gap-1.5 cursor-pointer">
            <span className="text-[10px] font-telemetry font-semibold text-slate-300 uppercase">
              {currentHex}
            </span>
            <input
              id="studio-track-color-custom"
              name="trackColorCustom"
              type="color"
              data-testid="studio-track-color-custom"
              aria-label="Custom track color"
              value={currentHex}
              onChange={(e) => scheduleColor(e.target.value)}
              onBlur={flushColor}
              className="w-6 h-5 rounded border border-slate-600 bg-transparent cursor-pointer p-0"
            />
          </label>
        </div>
        <div className="flex flex-wrap items-center gap-1.5">
          {TRACK_COLOR_SWATCHES.map((sw) => {
            const selected = currentHex === sw.hex.toUpperCase();
            return (
              <button
                key={sw.hex}
                type="button"
                title={`${sw.name} (${sw.hex})`}
                aria-label={`Track color: ${sw.name}`}
                aria-pressed={selected}
                onClick={() => applyImmediate(sw.hex)}
                className={`w-7 h-7 rounded-lg border-2 transition-transform cursor-pointer ${
                  selected
                    ? 'border-white scale-110 shadow-md'
                    : 'border-slate-700 hover:border-slate-400'
                }`}
                style={{ backgroundColor: sw.hex }}
              />
            );
          })}
        </div>
      </div>
    </div>
  );
}
