import { AlertTriangle, ArrowLeft, Cpu, RefreshCw, Sparkles } from 'lucide-react';
import { useEffect, useMemo, useRef, useState } from 'react';
import { APP_NAME } from '../appMeta';
import {
  bootEngineWithPrefetchedWasm,
  defaultLoadScript,
  EXECUTABLE_BASENAME,
  isChunkedWasmDevEnabled,
  prefetchChunkedGzipWasm,
  prefetchStaticGzipWasm,
  probeGodotWebScript,
  resolveGodotBaseUrl,
  type GodotFactory,
  type GodotWebEngineConstructor,
  type GodotWebEngineInstance,
} from './godotWasmLoader';
import { installWebRecorderHost } from './webRecorderHost';

export interface WebHostCanvasProps {
  baseUrl?: string;
}

type HostLoadPhase = 'probing' | 'loading' | 'compiling' | 'ready' | 'error';
type HostErrorKind = 'webgl' | 'missing-assets' | 'runtime';

interface HostLoadState {
  phase: HostLoadPhase;
  percent: number;
  message: string;
  errorKind: HostErrorKind | null;
  errorTitle: string;
  errorDetail: string;
}

interface GodotHostWindow {
  Engine?: GodotWebEngineConstructor;
  Godot?: GodotFactory;
}

const INITIAL_LOAD_STATE: HostLoadState = {
  phase: 'probing',
  percent: 6,
  message: 'Checking 3D graphics & engine files...',
  errorKind: null,
  errorTitle: '',
  errorDetail: '',
};

const ERROR_COPY: Record<HostErrorKind, { title: string; summary: string }> = {
  webgl: {
    title: 'WebGL2 Graphics Unavailable',
    summary:
      'Your browser or device could not start a WebGL2 context required for the 3D engine. Try enabling hardware acceleration or watch a stream from another host.',
  },
  'missing-assets': {
    title: '3D Engine Files Not Found',
    summary:
      'The Godot WebAssembly files (playhouse.js / .wasm / .pck) are not available on this host yet. Retry in a moment or watch a stream from a Linux PC or Android TV host.',
  },
  runtime: {
    title: 'Could Not Start 3D Engine',
    summary:
      'Something interrupted the browser 3D engine while downloading or starting up. You can retry or return to the portal.',
  },
};

function hasWebGL2Support(): boolean {
  if (typeof document === 'undefined') return false;
  try {
    const probeCanvas = document.createElement('canvas');
    const gl = probeCanvas.getContext('webgl2');
    if (!gl) return false;
    gl.getExtension('WEBGL_lose_context')?.loseContext();
    return true;
  } catch {
    return false;
  }
}

function classifyErrorKind(message: string): HostErrorKind {
  if (/webgl|context lost|graphics/i.test(message)) return 'webgl';
  if (/unavailable at|404|not-found|spa-html-fallback|playhouse\.js/i.test(message)) {
    return 'missing-assets';
  }
  return 'runtime';
}

function makeErrorState(kind: HostErrorKind, detail: string): HostLoadState {
  const copy = ERROR_COPY[kind];
  return {
    phase: 'error',
    percent: 0,
    message: copy.summary,
    errorKind: kind,
    errorTitle: copy.title,
    errorDetail: detail,
  };
}

/**
 * Fullscreen, bridge-free Godot 4.4 WebAssembly launcher (`/?play`).
 * Boots `./godot/playhouse.js` directly without React Studio UI or `window.PlayhouseGodot`.
 */
export function WebHostCanvas({ baseUrl }: WebHostCanvasProps) {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const [retryCount, setRetryCount] = useState<number>(0);
  const [loadState, setLoadState] = useState<HostLoadState>(INITIAL_LOAD_STATE);

  const resolvedBaseUrl = useMemo(() => resolveGodotBaseUrl(baseUrl), [baseUrl]);

  useEffect(() => {
    document.body.dataset.state = 'web-host';
    document.title = `${APP_NAME} — Play`;
  }, []);

  useEffect(() => {
    const container = containerRef.current;
    const canvas = canvasRef.current;
    if (!container || !canvas) return;

    let disposed = false;
    let activeEngine: GodotWebEngineInstance | null = null;
    const win = window as unknown as GodotHostWindow;
    const disposeRecorderHost = installWebRecorderHost(container, canvas);

    const handleContextLost = (event: Event) => {
      event.preventDefault();
      if (disposed) return;
      setLoadState(
        makeErrorState('webgl', 'WebGL2 graphics context was lost while running the 3D engine.'),
      );
    };
    canvas.addEventListener('webglcontextlost', handleContextLost);

    const updateProgress = (
      phase: HostLoadPhase,
      percent: number,
      message: string,
    ) => {
      if (disposed) return;
      setLoadState({
        phase,
        percent: Math.max(0, Math.min(100, Math.round(percent))),
        message,
        errorKind: null,
        errorTitle: '',
        errorDetail: '',
      });
    };

    const boot = async () => {
      setLoadState(INITIAL_LOAD_STATE);

      if (!hasWebGL2Support()) {
        setLoadState(
          makeErrorState(
            'webgl',
            'WebGL2 context creation returned null (disabled or unsupported GPU driver).',
          ),
        );
        return;
      }

      const probe = await probeGodotWebScript(resolvedBaseUrl);
      if (disposed) return;

      if (!probe.available) {
        setLoadState(
          makeErrorState(
            'missing-assets',
            `Missing ${probe.scriptUrl} (${probe.reason ?? 'not-found'})`,
          ),
        );
        return;
      }

      updateProgress('loading', 14, 'Loading Godot Web runtime...');

      try {
        if (typeof win.Engine !== 'function') {
          await defaultLoadScript(probe.scriptUrl);
        }
        if (disposed) return;

        const EngineCtor = win.Engine;
        if (typeof EngineCtor !== 'function') {
          throw new Error('Godot Web Engine constructor was not registered by playhouse.js');
        }

        const executablePath = `${resolvedBaseUrl}${EXECUTABLE_BASENAME}`;
        const wasmUrl = `${executablePath}.wasm`;
        const packUrl = `${executablePath}.pck`;
        const virtualPackPath = `${EXECUTABLE_BASENAME}.pck`;

        const handleEngineProgress = (loaded: number, total: number) => {
          const safeTotal = Number.isFinite(total) && total > 0 ? total : 0;
          const safeLoaded = Number.isFinite(loaded) && loaded > 0 ? loaded : 0;
          const pct =
            safeTotal > 0 ? Math.min(92, Math.max(16, (safeLoaded / safeTotal) * 92)) : 50;
          updateProgress('loading', pct, 'Downloading 3D engine & game pack...');
        };

        activeEngine = new EngineCtor({
          canvas,
          executable: executablePath,
          canvasResizePolicy: 0,
          focusCanvas: true,
          onProgress: handleEngineProgress,
        });

        const supportsSplitBoot =
          typeof activeEngine.init === 'function' &&
          typeof activeEngine.preloadFile === 'function' &&
          typeof activeEngine.start === 'function';

        if (supportsSplitBoot) {
          const canBootPrefetched =
            typeof win.Godot === 'function' &&
            typeof activeEngine.config?.getModuleConfig === 'function' &&
            typeof activeEngine.config?.getGodotConfig === 'function';
          const chunkedEnabled = isChunkedWasmDevEnabled();

          let prefetchedWasm: Response | null = null;
          if (canBootPrefetched) {
            if (chunkedEnabled) {
              prefetchedWasm = await prefetchChunkedGzipWasm(
                wasmUrl,
                undefined,
                handleEngineProgress,
              );
            }
            if (!prefetchedWasm) {
              prefetchedWasm = await prefetchStaticGzipWasm(
                wasmUrl,
                undefined,
                handleEngineProgress,
              );
            }
          }
          if (disposed) return;

          if (prefetchedWasm && canBootPrefetched && typeof win.Godot === 'function') {
            updateProgress('compiling', 95, 'Compiling WebAssembly & starting 3D world...');
            await bootEngineWithPrefetchedWasm({
              engine: activeEngine,
              godotFactory: win.Godot,
              executablePath,
              packUrl,
              virtualPackPath,
              prefetchedWasm,
              cacheMode: chunkedEnabled ? 'no-store' : 'default',
              tryStaticGzipPack: !chunkedEnabled,
              isDisposed: () => disposed,
            });
          } else {
            await Promise.all([
              activeEngine.init!(executablePath),
              activeEngine.preloadFile!(packUrl, virtualPackPath),
            ]);
            if (disposed) return;
            updateProgress('compiling', 95, 'Compiling WebAssembly & starting 3D world...');
            await activeEngine.start!({
              canvas,
              args: ['--main-pack', virtualPackPath],
              onProgress: handleEngineProgress,
            });
          }
        } else {
          await activeEngine.startGame({
            canvas,
            executable: executablePath,
            onProgress: handleEngineProgress,
          });
        }

        if (disposed) return;
        updateProgress('ready', 100, 'Engine running');
      } catch (err) {
        if (disposed) return;
        try {
          win.Engine?.unload?.();
        } catch {
          // Ignore unload errors
        }
        const detail = err instanceof Error ? err.message : String(err);
        setLoadState(makeErrorState(classifyErrorKind(detail), detail));
      }
    };

    void boot();

    return () => {
      disposed = true;
      canvas.removeEventListener('webglcontextlost', handleContextLost);
      disposeRecorderHost();
      try {
        activeEngine?.requestQuit?.();
      } catch {
        // Ignore teardown errors
      }
      activeEngine = null;
    };
  }, [resolvedBaseUrl, retryCount]);

  const showLoading = loadState.phase !== 'ready' && loadState.phase !== 'error';
  const showError = loadState.phase === 'error';

  return (
    <div
      ref={containerRef}
      data-testid="web-host-viewport"
      data-host-phase={loadState.phase}
      onContextMenu={(e) => e.preventDefault()}
      className="fixed inset-0 overflow-hidden bg-[#18243A] no-touch-callout"
    >
      <canvas
        ref={canvasRef}
        id="playhouse-web-host-canvas"
        data-testid="web-host-canvas"
        onContextMenu={(e) => e.preventDefault()}
        onMouseDown={(e) => {
          if (e.button === 1) e.preventDefault();
        }}
        onAuxClick={(e) => {
          if (e.button === 1) e.preventDefault();
        }}
        className="absolute block no-touch-callout"
      />

      {showLoading && (
        <div
          role="status"
          aria-live="polite"
          data-testid="web-host-loading"
          className="fixed inset-0 z-10 flex flex-col items-center justify-center bg-gradient-to-b from-[#F0F7FF] via-[#FFFDF7] to-[#FFF6E8] px-5 text-[#18243A]"
        >
          <div className="w-full max-w-md space-y-5 rounded-3xl border-[3px] border-[#18243A] bg-[#FFFDF7] p-6 text-center shadow-[0_8px_0_#18243A] sm:p-8">
            <div className="mx-auto inline-flex items-center gap-2 rounded-full border-[3px] border-[#18243A] bg-[#29A8FF] px-4 py-1 font-display text-xs font-bold uppercase tracking-wider text-white shadow-[0_3px_0_#18243A]">
              <Sparkles className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
              <span>Godot 4.4 Web Host</span>
            </div>

            <div className="space-y-1">
              <h1 className="font-display text-2xl font-bold tracking-tight text-[#18243A] sm:text-3xl">
                Starting {APP_NAME}
              </h1>
              <p className="text-xs font-semibold text-[#526585] sm:text-sm">
                Fetching 3D engine &amp; die-cast track pack...
              </p>
            </div>

            <div className="space-y-2">
              <div className="h-5 w-full overflow-hidden rounded-full border-[3px] border-[#18243A] bg-[#E2EEFA]">
                <div
                  className="h-full rounded-r-full bg-[#29A8FF] transition-all duration-200"
                  style={{ width: `${Math.max(6, Math.min(100, loadState.percent))}%` }}
                />
              </div>
              <div className="flex items-center justify-between gap-2 text-xs font-bold text-[#364663]">
                <span className="inline-flex items-center gap-1.5 truncate">
                  <Cpu className="h-3.5 w-3.5 shrink-0 text-[#29A8FF]" aria-hidden="true" />
                  <span className="truncate">{loadState.message}</span>
                </span>
                <span className="font-telemetry shrink-0 text-[#18243A]">
                  {loadState.percent}%
                </span>
              </div>
            </div>

            <div className="pt-1">
              <a
                href="./"
                data-testid="web-host-loading-back"
                className="inline-flex min-h-[40px] items-center gap-1.5 rounded-xl border-[2px] border-[#18243A] bg-[#F0F7FF] px-3.5 py-1.5 font-display text-xs font-bold text-[#18243A] transition-colors hover:bg-[#E1F0FF]"
              >
                <ArrowLeft className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
                <span>Back to Portal</span>
              </a>
            </div>
          </div>
        </div>
      )}

      {showError && (
        <div
          role="alert"
          data-testid="web-host-error"
          className="fixed inset-0 z-20 flex flex-col items-center justify-center bg-gradient-to-b from-[#F0F7FF] via-[#FFFDF7] to-[#FFF6E8] px-5 text-[#18243A]"
        >
          <div className="w-full max-w-md space-y-5 rounded-3xl border-[3px] border-[#18243A] bg-[#FFFDF7] p-6 shadow-[0_8px_0_#18243A] sm:p-8">
            <div className="flex items-start gap-3.5">
              <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl border-[3px] border-[#18243A] bg-[#FF8A2B] text-white shadow-[0_4px_0_#18243A]">
                <AlertTriangle className="h-6 w-6" aria-hidden="true" />
              </div>
              <div className="space-y-1">
                <h1 className="font-display text-xl font-bold tracking-tight text-[#18243A]">
                  {loadState.errorTitle}
                </h1>
                <p className="text-xs font-medium leading-relaxed text-[#364663] sm:text-sm">
                  {loadState.message}
                </p>
              </div>
            </div>

            {loadState.errorDetail && (
              <div className="rounded-xl border-[2px] border-[#18243A]/20 bg-[#F0F7FF] px-3 py-2 font-mono text-[11px] break-words text-[#364663]">
                {loadState.errorDetail}
              </div>
            )}

            <div className="flex flex-col-reverse gap-3 sm:flex-row sm:justify-end">
              <a
                href="./"
                data-testid="web-host-back-portal"
                className="inline-flex min-h-[44px] items-center justify-center gap-2 rounded-2xl border-[3px] border-[#18243A] bg-[#FFFDF7] px-4 py-2 font-display text-sm font-bold text-[#18243A] shadow-[0_4px_0_#18243A] transition-transform hover:-translate-y-0.5 hover:shadow-[0_6px_0_#18243A] active:translate-y-[2px] active:shadow-[0_2px_0_#18243A]"
              >
                <ArrowLeft className="h-4 w-4 shrink-0" aria-hidden="true" />
                <span>Back to Portal</span>
              </a>

              <button
                type="button"
                onClick={() => setRetryCount((c) => c + 1)}
                data-testid="web-host-retry"
                className="inline-flex min-h-[44px] items-center justify-center gap-2 rounded-2xl border-[3px] border-[#18243A] bg-[#29A8FF] px-5 py-2 font-display text-sm font-bold text-white shadow-[0_4px_0_#18243A] transition-transform hover:-translate-y-0.5 hover:shadow-[0_6px_0_#18243A] active:translate-y-[2px] active:shadow-[0_2px_0_#18243A] cursor-pointer"
              >
                <RefreshCw className="h-4 w-4 shrink-0" aria-hidden="true" />
                <span>Retry</span>
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
