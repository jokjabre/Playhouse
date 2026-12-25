import { Gauge, Timer } from 'lucide-react';
import type {
  FpsCapSetting,
  GraphicsProfileSource,
  GraphicsQuality,
  GraphicsTier,
} from '../../types';
import { GraphicsQualityControl } from '../controls/GraphicsQualityControl';
import type { DiagnosticsRegistrar } from '../hud/useRenderDiagnostics';
import { DiagnosticsCard } from './DiagnosticsCard';

const FPS_CAP_OPTIONS: readonly { value: FpsCapSetting; label: string }[] = [
  { value: 60, label: '60 FPS' },
  { value: 30, label: '30 FPS' },
  { value: 0, label: 'Uncapped' },
];

export interface DisplayPerformanceSectionProps {
  graphicsTier: GraphicsTier;
  graphicsSource: GraphicsProfileSource;
  fpsCap?: FpsCapSetting;
  diagnosticScale?: number;
  pinFps: boolean;
  debugMode?: boolean;
  registerDiagListener: DiagnosticsRegistrar;
  onSelectGraphicsQuality: (quality: GraphicsQuality) => void;
  onAutoDetectGraphicsQuality: () => void;
  onSelectFpsCap?: (cap: FpsCapSetting) => void;
  onSelectDiagnosticScale?: (scale: number) => void;
  onTogglePinFps: (pinned: boolean) => void;
}

export function DisplayPerformanceSection({
  graphicsTier,
  graphicsSource,
  fpsCap = 60,
  diagnosticScale = 0,
  pinFps,
  debugMode = false,
  registerDiagListener,
  onSelectGraphicsQuality,
  onAutoDetectGraphicsQuality,
  onSelectFpsCap,
  onSelectDiagnosticScale,
  onTogglePinFps,
}: DisplayPerformanceSectionProps) {
  const effectivePinFps = pinFps || debugMode;

  return (
    <div className="space-y-4">
      <div className="space-y-0.5">
        <h3 className="text-sm font-display font-bold text-white">Display &amp; Performance</h3>
        <p className="text-[11px] text-slate-400">
          Device-local graphics quality and runtime performance diagnostics.
        </p>
      </div>

      <GraphicsQualityControl
        activeTier={graphicsTier}
        source={graphicsSource}
        onSelectQuality={onSelectGraphicsQuality}
        onAutoDetect={onAutoDetectGraphicsQuality}
      />

      {onSelectFpsCap && (
        <div
          data-testid="settings-fps-cap"
          className="space-y-2 rounded-xl bg-slate-800/60 border border-slate-700/80 p-2.5"
        >
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2 text-xs font-semibold text-slate-100">
              <Timer className="w-4 h-4 text-amber-400 shrink-0" />
              <span>Frame Rate Cap</span>
            </div>
            <span className="text-[10px] font-mono text-slate-400">
              {fpsCap === 0 ? 'Display paced' : `${fpsCap} Hz limit`}
            </span>
          </div>
          <div className="grid grid-cols-3 gap-1.5">
            {FPS_CAP_OPTIONS.map((opt) => {
              const active = fpsCap === opt.value;
              return (
                <button
                  key={opt.value}
                  type="button"
                  data-testid={`fps-cap-${opt.value}`}
                  aria-pressed={active}
                  onClick={() => onSelectFpsCap(opt.value)}
                  className={`min-h-[38px] rounded-xl border text-xs font-display font-bold transition-colors cursor-pointer ${
                    active
                      ? 'bg-amber-600 border-amber-400 text-white'
                      : 'bg-slate-800/80 border-slate-700 text-slate-200 hover:bg-slate-700'
                  }`}
                >
                  {opt.label}
                </button>
              );
            })}
          </div>
        </div>
      )}

      <DiagnosticsCard
        registerListener={registerDiagListener}
        diagnosticScale={diagnosticScale}
        onSelectDiagnosticScale={onSelectDiagnosticScale}
      />

      <div className="flex items-center justify-between rounded-xl border border-slate-700/80 bg-slate-800/60 p-3">
        <div className="space-y-0.5 pr-3">
          <div className="text-xs font-semibold text-white flex items-center gap-1.5">
            <Gauge className="w-3.5 h-3.5 text-emerald-400 shrink-0" />
            <span>Pin FPS badge</span>
          </div>
          <p className="text-[11px] text-slate-300 leading-snug">
            {debugMode
              ? 'Forced on while ?debug=1 diagnostics mode is active.'
              : 'Show a compact FPS pill in the bottom-left corner during live runs.'}
          </p>
        </div>
        <button
          type="button"
          role="switch"
          data-testid="settings-pin-fps-toggle"
          aria-checked={effectivePinFps}
          aria-label="Pin FPS badge"
          disabled={debugMode}
          onClick={() => onTogglePinFps(!pinFps)}
          className={`relative inline-flex h-6 w-11 shrink-0 items-center rounded-full transition-colors focus:outline-none focus:ring-2 focus:ring-[#FF5A0A] ${
            debugMode ? 'cursor-not-allowed opacity-70' : 'cursor-pointer'
          } ${effectivePinFps ? 'bg-[#FF5A0A]' : 'bg-slate-700'}`}
        >
          <span
            className={`inline-block h-4 w-4 transform rounded-full bg-white transition-transform ${
              effectivePinFps ? 'translate-x-6' : 'translate-x-1'
            }`}
          />
        </button>
      </div>
    </div>
  );
}
