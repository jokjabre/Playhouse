import type { GodotBridgeClient } from './godotBridge';

interface DevAudioEntry {
  packId: string;
  clipKey: string;
  url: string;
}

interface DevAudioManifest {
  clips?: DevAudioEntry[];
}

interface ViteHotContext {
  on: (event: string, cb: (payload: DevAudioEntry) => void) => void;
  off?: (event: string, cb: (payload: DevAudioEntry) => void) => void;
}

function getHotContext(): ViteHotContext | undefined {
  return (import.meta as ImportMeta & { hot?: ViteHotContext }).hot;
}

function arrayBufferToBase64(buffer: ArrayBuffer): string {
  const bytes = new Uint8Array(buffer);
  const chunkSize = 0x8000;
  const parts: string[] = [];
  for (let i = 0; i < bytes.length; i += chunkSize) {
    parts.push(String.fromCharCode(...bytes.subarray(i, i + chunkSize)));
  }
  return btoa(parts.join(''));
}

async function pushDevWavClip(
  bridge: GodotBridgeClient,
  entry: DevAudioEntry,
  signal: AbortSignal,
): Promise<void> {
  const res = await fetch(`${entry.url}?t=${Date.now()}`, {
    cache: 'no-store',
    signal,
  });
  if (!res.ok) return;
  const buffer = await res.arrayBuffer();
  if (signal.aborted || buffer.byteLength === 0) return;
  bridge.loadWavClip(entry.packId, entry.clipKey, arrayBufferToBase64(buffer));
}

/**
 * Dev-only hot-swap watcher: pushes `.wav` files from `tv-godot/assets/audio/<pack>/<clip>.wav`
 * into the running Godot Web engine on boot and whenever files change on disk.
 * Tree-shaken completely out of production builds (`import.meta.hot` is falsy).
 */
export function attachDevAudioHotSwap(bridge: GodotBridgeClient): () => void {
  const hot = getHotContext();
  if (!hot) return () => {};

  const controller = new AbortController();

  const syncManifest = async () => {
    try {
      const res = await fetch('/__dev/audio/manifest', {
        cache: 'no-store',
        signal: controller.signal,
      });
      if (!res.ok) return;
      const manifest = (await res.json()) as DevAudioManifest;
      const clips = Array.isArray(manifest.clips) ? manifest.clips : [];
      await Promise.all(
        clips.map((entry) =>
          pushDevWavClip(bridge, entry, controller.signal).catch(() => {
            // Ignore individual dev clip fetch errors during rapid edits
          }),
        ),
      );
    } catch {
      // Ignore abort or dev-server disconnect
    }
  };

  void syncManifest();

  const onWavChanged = (entry: DevAudioEntry) => {
    if (!entry || !entry.packId || !entry.clipKey || !entry.url) return;
    void pushDevWavClip(bridge, entry, controller.signal).catch(() => {
      // Ignore aborted/transient file-write reads
    });
  };

  hot.on('playhouse:audio-wav-changed', onWavChanged);

  return () => {
    controller.abort();
    hot.off?.('playhouse:audio-wav-changed', onWavChanged);
  };
}
