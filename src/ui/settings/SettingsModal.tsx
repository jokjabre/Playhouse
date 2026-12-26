import {
  Download,
  Monitor,
  RotateCcw,
  Settings,
  SlidersHorizontal,
  Tv,
  X,
} from 'lucide-react';
import { type ReactNode, useEffect, useState } from 'react';
import type {
  LanStreamStats,
  LanStreamStatus,
  StreamQualityPreset,
  WebStreamSignalingKind,
} from '../../cloud';
import type {
  FpsCapSetting,
  GraphicsProfileSource,
  GraphicsQuality,
  GraphicsTier,
} from '../../types';
import type { DiagnosticsRegistrar } from '../hud/useRenderDiagnostics';
import { DevicesSection } from './DevicesSection';
import { DisplayPerformanceSection } from './DisplayPerformanceSection';
import { InstallSoftwareSection } from './InstallSoftwareSection';
import { InterfaceSection } from './InterfaceSection';
import { ResetSection } from './ResetSection';

export type SettingsSectionId = 'display' | 'interface' | 'devices' | 'app' | 'reset';

export interface SettingsModalProps {
  isOpen: boolean;
  initialSection?: SettingsSectionId;
  onClose: () => void;
  activeShowName?: string;
  savedTvRoomCode?: string | null;
  remoteRoomCode?: string | null;
  cleanTvView: boolean;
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
  onSendToTv: () => void;
  onOpenPairModal: () => void;
  onToggleCleanTvView: (value: boolean) => void;
  onResetFactory: () => void;
  lanStream?: {
    active: boolean;
    roomCode: string;
    status: LanStreamStatus;
    statusMessage?: string;
    stats: LanStreamStats | null;
    lanUrls: string[];
    preset: StreamQualityPreset;
    includeAudio: boolean;
    transport: WebStreamSignalingKind | null;
    onSelectPreset: (preset: StreamQualityPreset) => void;
    onToggleIncludeAudio: (include: boolean) => void;
    onToggleStream: () => void;
  };
}

interface SectionMeta {
  id: SettingsSectionId;
  label: string;
  icon: typeof Monitor;
}

const SETTINGS_SECTIONS: readonly SectionMeta[] = [
  { id: 'display', label: 'Display & Performance', icon: Monitor },
  { id: 'interface', label: 'Interface', icon: SlidersHorizontal },
  { id: 'devices', label: 'Devices', icon: Tv },
  { id: 'app', label: 'Install Software', icon: Download },
  { id: 'reset', label: 'Reset', icon: RotateCcw },
];

export function SettingsModal({
  isOpen,
  initialSection = 'display',
  onClose,
  activeShowName = 'Active Scene',
  savedTvRoomCode,
  remoteRoomCode,
  cleanTvView,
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
  onSendToTv,
  onOpenPairModal,
  onToggleCleanTvView,
  onResetFactory,
  lanStream,
}: SettingsModalProps) {
  const [activeSection, setActiveSection] = useState<SettingsSectionId>(initialSection);

  useEffect(() => {
    if (isOpen) {
      setActiveSection(initialSection);
    }
  }, [isOpen, initialSection]);

  useEffect(() => {
    if (!isOpen) return;
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        onClose();
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [isOpen, onClose]);

  if (!isOpen) return null;

  const sectionContent: Record<SettingsSectionId, () => ReactNode> = {
    display: () => (
      <DisplayPerformanceSection
        graphicsTier={graphicsTier}
        graphicsSource={graphicsSource}
        fpsCap={fpsCap}
        diagnosticScale={diagnosticScale}
        pinFps={pinFps}
        debugMode={debugMode}
        registerDiagListener={registerDiagListener}
        onSelectGraphicsQuality={onSelectGraphicsQuality}
        onAutoDetectGraphicsQuality={onAutoDetectGraphicsQuality}
        onSelectFpsCap={onSelectFpsCap}
        onSelectDiagnosticScale={onSelectDiagnosticScale}
        onTogglePinFps={onTogglePinFps}
      />
    ),
    interface: () => (
      <InterfaceSection
        cleanTvView={cleanTvView}
        onToggleCleanTvView={onToggleCleanTvView}
      />
    ),
    devices: () => (
      <DevicesSection
        activeShowName={activeShowName}
        savedTvRoomCode={savedTvRoomCode}
        remoteRoomCode={remoteRoomCode}
        onSendToTv={onSendToTv}
        onOpenPairModal={onOpenPairModal}
        lanStream={lanStream}
      />
    ),
    app: () => <InstallSoftwareSection />,
    reset: () => <ResetSection onResetFactory={onResetFactory} />,
  };

  return (
    <div
      role="dialog"
      aria-label="Settings"
      aria-modal="true"
      data-testid="settings-modal"
      className="fixed inset-0 z-50 flex items-center justify-center p-0 md:p-4 bg-slate-950/80 backdrop-blur-sm animate-fade-in"
      onClick={onClose}
    >
      <div
        className="w-full h-full md:h-auto md:max-w-[740px] md:max-h-[90vh] flex flex-col overflow-hidden rounded-none md:rounded-2xl border-0 md:border md:border-white/15 bg-slate-900/95 shadow-2xl text-slate-100"
        onClick={(e) => e.stopPropagation()}
      >
        {/* Header */}
        <div className="shrink-0 flex items-center justify-between px-5 py-3.5 border-b border-white/10">
          <div className="flex items-center gap-2.5 min-w-0">
            <div className="w-8 h-8 rounded-xl bg-[#FF5A0A]/15 border border-[#FF5A0A]/30 flex items-center justify-center text-[#FF5A0A] shrink-0">
              <Settings className="w-4 h-4" />
            </div>
            <div className="min-w-0">
              <h2 className="text-base font-display font-bold text-white tracking-wide truncate">
                Settings
              </h2>
              <p className="text-[11px] text-slate-400 truncate">
                Device preferences, casting, and shortcuts
              </p>
            </div>
          </div>
          <button
            type="button"
            data-testid="settings-close"
            data-tv-autofocus="true"
            onClick={onClose}
            className="min-w-[40px] min-h-[40px] rounded-xl bg-slate-800/80 hover:bg-slate-700 border border-slate-700 flex items-center justify-center text-slate-400 hover:text-white transition-colors cursor-pointer shrink-0"
            aria-label="Close Settings"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        {/* Nav + Section Body */}
        <div className="flex-1 min-h-0 flex flex-col md:flex-row overflow-hidden">
          <div
            role="tablist"
            aria-label="Settings sections"
            className="shrink-0 flex flex-row md:flex-col gap-1.5 md:gap-1 overflow-x-auto md:overflow-y-auto px-3 py-2.5 md:p-3 md:w-52 border-b md:border-b-0 md:border-r border-white/10"
          >
            {SETTINGS_SECTIONS.map(({ id, label, icon: Icon }) => {
              const active = activeSection === id;
              return (
                <button
                  key={id}
                  id={`settings-tab-${id}`}
                  type="button"
                  role="tab"
                  aria-selected={active}
                  aria-controls={`settings-panel-${id}`}
                  data-testid={`settings-nav-${id}`}
                  onClick={() => setActiveSection(id)}
                  className={`shrink-0 whitespace-nowrap min-h-[40px] px-3 py-2 rounded-xl text-xs font-display font-bold flex items-center gap-2 transition-colors cursor-pointer text-left ${
                    active
                      ? 'bg-[#FF5A0A] text-white shadow-sm shadow-[#FF5A0A]/25'
                      : 'bg-slate-800/70 md:bg-transparent text-slate-300 hover:bg-slate-800 hover:text-white'
                  }`}
                >
                  <Icon className="w-4 h-4 shrink-0" />
                  <span>{label}</span>
                </button>
              );
            })}
          </div>

          <section
            id={`settings-panel-${activeSection}`}
            role="tabpanel"
            aria-labelledby={`settings-tab-${activeSection}`}
            data-testid={`settings-section-${activeSection}`}
            className="flex-1 min-h-0 overflow-y-auto p-4 sm:p-5"
          >
            {sectionContent[activeSection]()}
          </section>
        </div>
      </div>
    </div>
  );
}
