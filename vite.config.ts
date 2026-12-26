import tailwindcss from '@tailwindcss/vite';
import react from '@vitejs/plugin-react';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import zlib from 'node:zlib';
import { defineConfig, type Plugin } from 'vite';
import { VitePWA } from 'vite-plugin-pwa';

const GODOT_ASSET_MIME: Record<string, string> = {
  '.js': 'text/javascript; charset=utf-8',
  '.wasm': 'application/wasm',
  '.pck': 'application/octet-stream',
  '.html': 'text/html; charset=utf-8',
  '.png': 'image/png',
};

function buildStandaloneGodotHtml(rawHtml: string): string {
  const startGamePattern = /engine\.startGame\(\{[\s\S]*?\}\)\.then\(\(\) => \{\s*setStatusMode\('hidden'\);\s*\}, displayFailureNotice\);/;
  if (!startGamePattern.test(rawHtml)) {
    return rawHtml;
  }

  const chunkedBootScript = `(async function bootStandalonePlayhouse() {
		const boundFetch = window.fetch.bind(window);
		const updateProgress = (current, total) => {
			if (current > 0 && total > 0) {
				statusProgress.value = current;
				statusProgress.max = total;
			} else {
				statusProgress.removeAttribute('value');
				statusProgress.removeAttribute('max');
			}
		};

		// Reveal the native TV Presentation HUD when opened directly at /godot/playhouse.html
		const prevEventHandler = window.onPlayhouseGodotEvent;
		window.onPlayhouseGodotEvent = (type, payload) => {
			if (type === 'ready' && window.PlayhouseGodot && typeof window.PlayhouseGodot.setEmbeddedMode === 'function') {
				try {
					window.PlayhouseGodot.setEmbeddedMode(false);
				} catch (_e) {}
			}
			if (typeof prevEventHandler === 'function') {
				prevEventHandler(type, payload);
			}
		};

		let manifest = null;
		try {
			const manifestRes = await boundFetch('./playhouse.wasm.chunks.json', { cache: 'no-store' });
			if (manifestRes.ok && /json/i.test(manifestRes.headers.get('content-type') || '')) {
				manifest = await manifestRes.json();
			}
		} catch (_e) {
			manifest = null;
		}

		if (
			typeof window.Godot === 'function' &&
			engine.config &&
			typeof engine.config.getModuleConfig === 'function' &&
			typeof engine.config.getGodotConfig === 'function'
		) {
			let wasmBytes = null;

			if (manifest && Number(manifest.totalBytes) > 0 && typeof DecompressionStream === 'function') {
				const totalBytes = Number(manifest.totalBytes);
				const chunkSize = Math.max(65536, Number(manifest.chunkSize) || 1048576);
				const chunkCount = Math.ceil(totalBytes / chunkSize);
				const chunks = new Array(chunkCount);
				let loadedBytes = 0;
				let nextIdx = 0;

				const worker = async () => {
					while (nextIdx < chunkCount) {
						const idx = nextIdx++;
						const res = await boundFetch('./playhouse.wasm.gz?chunk=' + idx + '&size=' + chunkSize, { cache: 'no-store' });
						if (!res.ok) {
							throw new Error('Failed loading WASM chunk ' + idx + ' (HTTP ' + res.status + ')');
						}
						const bytes = new Uint8Array(await res.arrayBuffer());
						chunks[idx] = bytes;
						loadedBytes += bytes.byteLength;
						updateProgress(loadedBytes, totalBytes);
					}
				};

				await Promise.all([worker(), worker()]);
				const combined = new Uint8Array(loadedBytes);
				let offset = 0;
				for (const part of chunks) {
					combined.set(part, offset);
					offset += part.byteLength;
				}
				const wasmStream = new Blob([combined]).stream().pipeThrough(new DecompressionStream('gzip'));
				wasmBytes = await new Response(wasmStream).arrayBuffer();
			} else {
				try {
					const gzRes = await boundFetch('./playhouse.wasm.gz');
					if (gzRes.ok) {
						const raw = new Uint8Array(await gzRes.arrayBuffer());
						if (raw.byteLength >= 4 && raw[0] === 0x1f && raw[1] === 0x8b && typeof DecompressionStream === 'function') {
							const wasmStream = new Blob([raw]).stream().pipeThrough(new DecompressionStream('gzip'));
							wasmBytes = await new Response(wasmStream).arrayBuffer();
						} else if (raw.byteLength >= 4 && raw[0] === 0x00 && raw[1] === 0x61 && raw[2] === 0x73 && raw[3] === 0x6d) {
							wasmBytes = raw.buffer;
						}
					}
				} catch (_e) {
					wasmBytes = null;
				}
			}

			if (wasmBytes) {
				let packBuffer = null;
				try {
					const pckGzRes = await boundFetch('./playhouse.pck.gz');
					if (pckGzRes.ok) {
						const rawPck = new Uint8Array(await pckGzRes.arrayBuffer());
						if (rawPck.byteLength >= 2 && rawPck[0] === 0x1f && rawPck[1] === 0x8b && typeof DecompressionStream === 'function') {
							const pckStream = new Blob([rawPck]).stream().pipeThrough(new DecompressionStream('gzip'));
							packBuffer = await new Response(pckStream).arrayBuffer();
						} else if (rawPck.byteLength >= 4 && rawPck[0] === 0x47 && rawPck[1] === 0x44 && rawPck[2] === 0x50 && rawPck[3] === 0x43) {
							packBuffer = rawPck.buffer;
						}
					}
				} catch (_e) {
					packBuffer = null;
				}
				if (!packBuffer) {
					const packRes = await boundFetch('./playhouse.pck');
					if (!packRes.ok) {
						throw new Error('Failed loading playhouse.pck (HTTP ' + packRes.status + ')');
					}
					packBuffer = await packRes.arrayBuffer();
				}
				const wasmBuffer = wasmBytes;

				const wasmResponse = new Response(wasmBuffer, {
					status: 200,
					headers: { 'content-type': 'application/wasm' },
				});
				let rejectInstantiate = null;
				const instantiateFailure = new Promise((_res, rej) => {
					rejectInstantiate = rej;
				});
				const moduleConfig = engine.config.getModuleConfig('./playhouse', wasmResponse);
				moduleConfig.instantiateWasm = (imports, onSuccess) => {
					WebAssembly.instantiate(wasmBuffer, imports)
						.then((result) => onSuccess(result.instance, result.module))
						.catch((err) => rejectInstantiate && rejectInstantiate(err));
					return {};
				};

				const rtenv = await Promise.race([window.Godot(moduleConfig), instantiateFailure]);
				await rtenv.initFS(Array.isArray(engine.config.persistentPaths) ? engine.config.persistentPaths : ['/userfs']);
				engine.rtenv = rtenv;
				const godotConfig = engine.config.getGodotConfig(() => {
					engine.rtenv = null;
				});
				rtenv.initConfig(godotConfig);
				rtenv.copyToFS('playhouse.pck', packBuffer);
				rtenv.callMain(['--main-pack', 'playhouse.pck']);
				setStatusMode('hidden');
				return;
			}
		}

		await engine.startGame({ onProgress: updateProgress });
		setStatusMode('hidden');
	}().catch(displayFailureNotice));`;

  return rawHtml.replace(startGamePattern, chunkedBootScript);
}

const MAX_GODOT_CHUNK_BYTES = 4 * 1024 * 1024;
const DEFAULT_GODOT_CHUNK_BYTES = 2 * 1024 * 1024;

/**
 * Serves `public/godot/*` with cached gzip compression and a chunked-gzip endpoint
 * (`/godot/playhouse.wasm.gz?chunk=N&size=2097152`) in Vite dev/preview.
 *
 * Godot's uncompressed `.wasm` is ~43.7 MB (~9.5 MB gzipped). Serving 2 MiB binary
 * chunks over standard `200 OK` responses keeps every response well below reverse-proxy
 * and Cloud Run size limits, avoids proxy decompression, and bypasses Vite's
 * `watch: null` public-directory cache when `public/godot/` is built after startup.
 */
function godotGzipStaticPlugin(): Plugin {
  const gzipCache = new Map<string, { mtimeMs: number; size: number; gzipped: Buffer }>();
  const godotPublicDir = path.resolve(import.meta.dirname, 'public', 'godot');

  const getGzipEntry = (filePath: string) => {
    let stat: fs.Stats;
    try {
      stat = fs.statSync(filePath);
      if (!stat.isFile()) return null;
    } catch {
      return null;
    }
    let cached = gzipCache.get(filePath);
    if (!cached || cached.mtimeMs !== stat.mtimeMs || cached.size !== stat.size) {
      const raw = fs.readFileSync(filePath);
      cached = {
        mtimeMs: stat.mtimeMs,
        size: stat.size,
        gzipped: zlib.gzipSync(raw, { level: 6 }),
      };
      gzipCache.set(filePath, cached);
    }
    return cached;
  };

  const attachMiddleware = (middlewares: {
    use: (
      handler: (
        req: { url?: string; method?: string; headers: Record<string, string | string[] | undefined> },
        res: {
          statusCode: number;
          setHeader: (name: string, value: string | number) => void;
          end: (chunk?: Buffer | string) => void;
        },
        next: () => void,
      ) => void,
    ) => void;
  }) => {
    middlewares.use((req, res, next) => {
      if ((req.method !== 'GET' && req.method !== 'HEAD') || !req.url) {
        next();
        return;
      }

      const parsedUrl = new URL(req.url, 'http://localhost');
      const pathname = parsedUrl.pathname;
      if (!pathname.startsWith('/godot/')) {
        next();
        return;
      }

      const relName = pathname.slice('/godot/'.length);
      if (!relName || relName.includes('..') || relName.includes('/')) {
        next();
        return;
      }

      // Virtual JSON manifest for chunked-gzip `.wasm` (e.g. `/godot/playhouse.wasm.chunks.json`)
      if (relName.endsWith('.wasm.chunks.json')) {
        const wasmName = relName.slice(0, -'.chunks.json'.length);
        const wasmPath = path.join(godotPublicDir, wasmName);
        const cached = getGzipEntry(wasmPath);
        if (!cached) {
          next();
          return;
        }
        const chunkSize = 1024 * 1024;
        const manifest = JSON.stringify({
          file: `${wasmName}.gz`,
          totalBytes: cached.gzipped.length,
          uncompressedBytes: cached.size,
          chunkSize,
          chunks: Math.ceil(cached.gzipped.length / chunkSize),
        });
        res.setHeader('Content-Type', 'application/json; charset=utf-8');
        res.setHeader('Cache-Control', 'no-cache');
        res.setHeader('Content-Length', Buffer.byteLength(manifest));
        res.statusCode = 200;
        if (req.method === 'HEAD') {
          res.end();
          return;
        }
        res.end(manifest);
        return;
      }

      // Virtual chunked-gzip endpoint for `.wasm.gz` (e.g. `/godot/playhouse.wasm.gz?chunk=0&size=1048576`)
      if (relName.endsWith('.wasm.gz')) {
        const wasmPath = path.join(godotPublicDir, relName.slice(0, -'.gz'.length));
        const cached = getGzipEntry(wasmPath);
        if (!cached) {
          next();
          return;
        }

        res.setHeader('Content-Type', 'application/octet-stream');
        res.setHeader('Cache-Control', 'no-cache');
        res.setHeader('X-Godot-Chunked-Gzip', '1');
        res.setHeader('X-Total-Size', cached.gzipped.length);
        res.setHeader('X-Uncompressed-Size', cached.size);

        if (req.method === 'HEAD') {
          res.statusCode = 200;
          res.end();
          return;
        }

        const chunkParam = parsedUrl.searchParams.get('chunk');
        if (chunkParam !== null) {
          const chunkIdx = Number.parseInt(chunkParam, 10);
          const rawChunkSize = Number.parseInt(
            parsedUrl.searchParams.get('size') ?? String(DEFAULT_GODOT_CHUNK_BYTES),
            10,
          );
          const chunkSize = Number.isFinite(rawChunkSize)
            ? Math.min(MAX_GODOT_CHUNK_BYTES, Math.max(65536, rawChunkSize))
            : DEFAULT_GODOT_CHUNK_BYTES;

          if (!Number.isFinite(chunkIdx) || chunkIdx < 0) {
            res.statusCode = 400;
            res.end('Invalid chunk index');
            return;
          }

          const start = chunkIdx * chunkSize;
          if (start >= cached.gzipped.length) {
            res.statusCode = 416;
            res.end('Chunk out of range');
            return;
          }
          const slice = cached.gzipped.subarray(start, Math.min(cached.gzipped.length, start + chunkSize));
          res.setHeader('Content-Length', slice.length);
          res.statusCode = 200;
          res.end(slice);
          return;
        }

        res.setHeader('Content-Length', cached.gzipped.length);
        res.statusCode = 200;
        res.end(cached.gzipped);
        return;
      }

      const ext = path.extname(relName).toLowerCase();
      const contentType = GODOT_ASSET_MIME[ext];
      if (!contentType) {
        next();
        return;
      }

      const filePath = path.join(godotPublicDir, relName);
      let stat: fs.Stats;
      try {
        stat = fs.statSync(filePath);
        if (!stat.isFile()) {
          next();
          return;
        }
      } catch {
        next();
        return;
      }

      if (relName === 'playhouse.html') {
        const htmlBody = buildStandaloneGodotHtml(fs.readFileSync(filePath, 'utf8'));
        res.setHeader('Content-Type', contentType);
        res.setHeader('Cache-Control', 'no-cache');
        res.setHeader('Content-Length', Buffer.byteLength(htmlBody));
        res.statusCode = 200;
        if (req.method === 'HEAD') {
          res.end();
          return;
        }
        res.end(htmlBody);
        return;
      }

      const acceptEncoding = String(req.headers['accept-encoding'] ?? '');
      const supportsGzip = /\bgzip\b/i.test(acceptEncoding);

      res.setHeader('Content-Type', contentType);
      res.setHeader('Cache-Control', 'no-cache');
      res.setHeader('Vary', 'Accept-Encoding');

      if (!supportsGzip) {
        res.setHeader('Content-Length', stat.size);
        res.statusCode = 200;
        if (req.method === 'HEAD') {
          res.end();
          return;
        }
        res.end(fs.readFileSync(filePath));
        return;
      }

      const cached = getGzipEntry(filePath);
      if (!cached) {
        next();
        return;
      }

      res.setHeader('Content-Encoding', 'gzip');
      res.setHeader('Content-Length', cached.gzipped.length);
      res.statusCode = 200;
      if (req.method === 'HEAD') {
        res.end();
        return;
      }
      res.end(cached.gzipped);
    });
  };

  return {
    name: 'playhouse-godot-gzip-static',
    configureServer(server) {
      attachMiddleware(server.middlewares);
    },
    configurePreviewServer(server) {
      attachMiddleware(server.middlewares);
    },
  };
}

interface AppMetadataConfig {
  name: string;
  shortName: string;
  description: string;
}

function escapeHtmlAttr(value: string): string {
  return value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
}

function readAppMetadata(): AppMetadataConfig {
  const raw = JSON.parse(
    fs.readFileSync(path.resolve(import.meta.dirname, 'metadata.json'), 'utf8'),
  ) as { name?: string; description?: string };
  const name = raw.name?.trim() || 'Playhouse';
  const shortName = name.replace(/\s+/g, '');
  const description = raw.description?.trim() || '';
  return { name, shortName, description };
}

function appMetadataHtmlPlugin(): Plugin {
  return {
    name: 'playhouse-app-metadata-html',
    transformIndexHtml(html) {
      const meta = readAppMetadata();
      return html
        .replaceAll('%APP_NAME%', escapeHtmlAttr(meta.name))
        .replaceAll('%APP_SHORT_NAME%', escapeHtmlAttr(meta.shortName))
        .replaceAll('%APP_DESCRIPTION%', escapeHtmlAttr(meta.description));
    },
  };
}

const DEFAULT_TV_APK_DOWNLOAD_URL =
  'https://github.com/JokJaBre/Playhouse/releases/latest/download/playhouse-tv.apk';

function resolveDownloadRedirectUrl(): string {
  const raw = (process.env.VITE_TV_APK_URL ?? '').trim();
  if (!raw) return DEFAULT_TV_APK_DOWNLOAD_URL;
  return raw.replace(/\/releases\/download\/tv-latest\//i, '/releases/latest/download/');
}

function downloadRedirectPlugin(): Plugin {
  return {
    name: 'playhouse-download-redirect',
    closeBundle() {
      const targetUrl = resolveDownloadRedirectUrl();
      const meta = readAppMetadata();
      const isDev = /dev-latest|playhouse-tv-dev\.apk/i.test(targetUrl);
      const label = isDev ? `${meta.name} Dev Android TV` : `${meta.name} Android TV`;
      const safeUrl = escapeHtmlAttr(targetUrl);
      const safeLabel = escapeHtmlAttr(label);
      const outDir = path.resolve(import.meta.dirname, 'dist', 'download');
      fs.mkdirSync(outDir, { recursive: true });
      fs.writeFileSync(
        path.join(outDir, 'index.html'),
        `<!doctype html>
<html lang="en">
  <head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0" />
    <title>Download ${safeLabel}</title>
    <meta http-equiv="refresh" content="0; url=${safeUrl}" />
    <script>window.location.replace(${JSON.stringify(targetUrl)});</script>
  </head>
  <body style="margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;background:#0f172a;color:#f8fafc;font-family:system-ui,-apple-system,sans-serif;text-align:center;padding:24px;">
    <div>
      <h1 style="margin:0 0 12px;font-size:1.25rem">Downloading ${safeLabel}…</h1>
      <p style="margin:0;color:#cbd5e1;font-size:0.95rem">If the download does not start automatically, <a href="${safeUrl}" style="color:#38bdf8;font-weight:600">tap here to download the APK</a>.</p>
    </div>
  </body>
</html>
`,
        'utf8',
      );
    },
  };
}

function devAudioHotSwapPlugin(): Plugin {
  const audioRoot = path.resolve(import.meta.dirname, 'tv-godot/assets/audio');
  const validPackId = /^[a-z0-9-]+$/;
  const validClipKey = /^[a-z0-9_]+$/;

  const parseAudioRelPath = (filePath: string): { packId: string; clipKey: string } | null => {
    const rel = path.relative(audioRoot, filePath).replace(/\\/g, '/');
    if (rel.startsWith('..') || !rel.toLowerCase().endsWith('.wav')) return null;
    const parts = rel.split('/');
    if (parts.length !== 2) return null;
    const packId = parts[0];
    const clipKey = parts[1].slice(0, -4);
    if (!validPackId.test(packId) || !validClipKey.test(clipKey)) return null;
    return { packId, clipKey };
  };

  return {
    name: 'playhouse-dev-audio-hot-swap',
    apply: 'serve',
    configureServer(server) {
      server.watcher.add(audioRoot);

      const notifyChange = (filePath: string) => {
        const parsed = parseAudioRelPath(filePath);
        if (!parsed) return;
        server.ws.send({
          type: 'custom',
          event: 'playhouse:audio-wav-changed',
          data: {
            packId: parsed.packId,
            clipKey: parsed.clipKey,
            url: `/__dev/audio/${parsed.packId}/${parsed.clipKey}.wav`,
          },
        });
      };

      server.watcher.on('add', notifyChange);
      server.watcher.on('change', notifyChange);

      server.middlewares.use((req, res, next) => {
        const rawUrl = (req.url || '').split('?')[0];
        if (rawUrl === '/__dev/audio/manifest') {
          const clips: Array<{ packId: string; clipKey: string; url: string }> = [];
          if (fs.existsSync(audioRoot)) {
            for (const packEntry of fs.readdirSync(audioRoot, { withFileTypes: true })) {
              if (!packEntry.isDirectory() || !validPackId.test(packEntry.name)) continue;
              const packDir = path.join(audioRoot, packEntry.name);
              for (const fileEntry of fs.readdirSync(packDir, { withFileTypes: true })) {
                if (!fileEntry.isFile() || !fileEntry.name.toLowerCase().endsWith('.wav')) continue;
                const clipKey = fileEntry.name.slice(0, -4);
                if (!validClipKey.test(clipKey)) continue;
                clips.push({
                  packId: packEntry.name,
                  clipKey,
                  url: `/__dev/audio/${packEntry.name}/${clipKey}.wav`,
                });
              }
            }
          }
          res.statusCode = 200;
          res.setHeader('Content-Type', 'application/json; charset=utf-8');
          res.setHeader('Cache-Control', 'no-store');
          res.end(JSON.stringify({ clips }));
          return;
        }

        const match = /^\/__dev\/audio\/([a-z0-9-]+)\/([a-z0-9_]+)\.wav$/i.exec(rawUrl);
        if (match) {
          const [, packId, clipKey] = match;
          const filePath = path.join(audioRoot, packId, `${clipKey}.wav`);
          if (!fs.existsSync(filePath)) {
            res.statusCode = 404;
            res.end('Not found');
            return;
          }
          res.statusCode = 200;
          res.setHeader('Content-Type', 'audio/wav');
          res.setHeader('Cache-Control', 'no-store');
          fs.createReadStream(filePath).pipe(res);
          return;
        }

        next();
      });
    },
  };
}

function godotStaticGzipBuildPlugin(): Plugin {
  return {
    name: 'playhouse-godot-static-gzip-build',
    apply: 'build',
    closeBundle() {
      const distGodotDir = path.resolve(import.meta.dirname, 'dist', 'godot');
      if (!fs.existsSync(distGodotDir)) return;

      const wasmPath = path.join(distGodotDir, 'playhouse.wasm');
      const wasmGzPath = path.join(distGodotDir, 'playhouse.wasm.gz');
      if (fs.existsSync(wasmPath)) {
        const raw = fs.readFileSync(wasmPath);
        const gzipped = zlib.gzipSync(raw, { level: 9 });
        fs.writeFileSync(wasmGzPath, gzipped);
        fs.unlinkSync(wasmPath);
      }

      const pckPath = path.join(distGodotDir, 'playhouse.pck');
      const pckGzPath = path.join(distGodotDir, 'playhouse.pck.gz');
      if (fs.existsSync(pckPath)) {
        const rawPck = fs.readFileSync(pckPath);
        const gzippedPck = zlib.gzipSync(rawPck, { level: 9 });
        fs.writeFileSync(pckGzPath, gzippedPck);
        fs.unlinkSync(pckPath);
      }

      for (const unusedAsset of ['playhouse.png', 'playhouse.icon.png', 'playhouse.apple-touch-icon.png']) {
        const target = path.join(distGodotDir, unusedAsset);
        if (fs.existsSync(target)) {
          fs.unlinkSync(target);
        }
      }

      const htmlPath = path.join(distGodotDir, 'playhouse.html');
      if (fs.existsSync(htmlPath)) {
        const rawHtml = fs.readFileSync(htmlPath, 'utf8');
        fs.writeFileSync(htmlPath, buildStandaloneGodotHtml(rawHtml), 'utf8');
      }
    },
  };
}

// Phase 2+ removal candidate: kept for offline Web-to-Web dev fallback signaling (/__stream/*).
function lanStreamSignalingPlugin(): Plugin {
  interface StreamRoom {
    code: string;
    offer: unknown;
    answer: unknown;
    hostIce: unknown[];
    viewerIce: unknown[];
    seq: number;
    hostUpdatedAt: number;
    viewerUpdatedAt: number;
    updatedAt: number;
  }

  const MAX_ROOMS = 32;
  const ROOM_TTL_MS = 10 * 60 * 1000;
  const rooms = new Map<string, StreamRoom>();

  const pruneRooms = () => {
    const now = Date.now();
    for (const [key, room] of rooms) {
      if (now - room.updatedAt > ROOM_TTL_MS) {
        rooms.delete(key);
      }
    }
    while (rooms.size > MAX_ROOMS) {
      const oldestKey = rooms.keys().next().value;
      if (!oldestKey) break;
      rooms.delete(oldestKey);
    }
  };

  const getLanIps = (): string[] => {
    const ips: string[] = [];
    const nets = os.networkInterfaces();
    for (const list of Object.values(nets)) {
      if (!list) continue;
      for (const entry of list) {
        if (entry.family === 'IPv4' && !entry.internal && !entry.address.startsWith('169.254.')) {
          ips.push(entry.address);
        }
      }
    }
    return ips;
  };

  const makeEmptyRoom = (code: string): StreamRoom => ({
    code,
    offer: null,
    answer: null,
    hostIce: [],
    viewerIce: [],
    seq: 0,
    hostUpdatedAt: 0,
    viewerUpdatedAt: 0,
    updatedAt: Date.now(),
  });

  const attachMiddleware = (middlewares: {
    use: (
      handler: (
        req: {
          url?: string;
          method?: string;
          on: (event: string, cb: (chunk: Buffer) => void) => void;
        },
        res: {
          statusCode: number;
          setHeader: (name: string, value: string | number) => void;
          end: (chunk?: string) => void;
        },
        next: () => void,
      ) => void,
    ) => void;
  }) => {
    middlewares.use((req, res, next) => {
      const rawUrl = (req.url || '').split('?')[0];
      if (!rawUrl.startsWith('/__stream/')) {
        next();
        return;
      }

      res.setHeader('Access-Control-Allow-Origin', '*');
      res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
      res.setHeader('Access-Control-Allow-Headers', 'Content-Type');
      res.setHeader('Cache-Control', 'no-store');

      if (req.method === 'OPTIONS') {
        res.statusCode = 204;
        res.end();
        return;
      }

      if (rawUrl === '/__stream/info' && req.method === 'GET') {
        res.statusCode = 200;
        res.setHeader('Content-Type', 'application/json; charset=utf-8');
        res.end(JSON.stringify({ lanIps: getLanIps() }));
        return;
      }

      const match = /^\/__stream\/room\/([a-z0-9]{1,12})$/i.exec(rawUrl);
      if (!match) {
        res.statusCode = 404;
        res.end('Not found');
        return;
      }

      const code = match[1].toUpperCase();
      pruneRooms();

      if (req.method === 'GET') {
        const room = rooms.get(code) ?? makeEmptyRoom(code);
        res.statusCode = 200;
        res.setHeader('Content-Type', 'application/json; charset=utf-8');
        res.end(JSON.stringify(room));
        return;
      }

      if (req.method === 'POST') {
        const chunks: Buffer[] = [];
        req.on('data', (chunk) => chunks.push(chunk));
        req.on('end', () => {
          let body: { role?: string; type?: string; payload?: unknown } = {};
          try {
            body = JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}');
          } catch {
            res.statusCode = 400;
            res.end(JSON.stringify({ error: 'Invalid JSON' }));
            return;
          }

          const now = Date.now();
          let room = rooms.get(code);
          if (!room || body.type === 'reset') {
            room = makeEmptyRoom(code);
            rooms.set(code, room);
          }

          if (body.type === 'offer') {
            room.offer = body.payload ?? null;
            room.answer = null;
            room.hostIce = [];
            room.viewerIce = [];
            room.hostUpdatedAt = now;
            room.seq += 1;
          } else if (body.type === 'answer') {
            room.answer = body.payload ?? null;
            room.viewerUpdatedAt = now;
            room.seq += 1;
          } else if (body.type === 'ice' && body.payload) {
            if (body.role === 'host' && room.hostIce.length < 64) {
              room.hostIce.push(body.payload);
              room.hostUpdatedAt = now;
              room.seq += 1;
            } else if (body.role === 'viewer' && room.viewerIce.length < 64) {
              room.viewerIce.push(body.payload);
              room.viewerUpdatedAt = now;
              room.seq += 1;
            }
          }
          room.updatedAt = now;

          res.statusCode = 200;
          res.setHeader('Content-Type', 'application/json; charset=utf-8');
          res.end(JSON.stringify({ ok: true, seq: room.seq }));
        });
        return;
      }

      res.statusCode = 405;
      res.end('Method not allowed');
    });
  };

  return {
    name: 'playhouse-lan-stream-signaling',
    configureServer(server) {
      attachMiddleware(server.middlewares);
    },
    configurePreviewServer(server) {
      attachMiddleware(server.middlewares);
    },
  };
}

export default defineConfig(() => {
  const appMeta = readAppMetadata();
  const isDevChannel = /dev-latest|playhouse-tv-dev\.apk/i.test(resolveDownloadRedirectUrl());
  const pwaName = isDevChannel ? `${appMeta.name} Dev` : appMeta.name;
  const pwaShortName = isDevChannel ? `${appMeta.shortName}Dev` : appMeta.shortName;
  const navigateFallbackDenylist = isDevChannel
    ? [/\/godot\//, /\/download(?:\/|$)/]
    : [/\/godot\//, /\/download(?:\/|$)/, /\/dev(?:\/|$)/];

  return {
    base: './',
    plugins: [
      appMetadataHtmlPlugin(),
      downloadRedirectPlugin(),
      godotGzipStaticPlugin(),
      godotStaticGzipBuildPlugin(),
      devAudioHotSwapPlugin(),
      lanStreamSignalingPlugin(),
      react(),
      tailwindcss(),
      VitePWA({
        registerType: 'prompt',
        injectRegister: null,
        includeAssets: ['icon.svg', 'apple-touch-icon.png', 'pwa-192x192.png', 'pwa-512x512.png', 'pwa-maskable-512x512.png'],
        manifest: {
          id: './',
          name: pwaName,
          short_name: pwaShortName,
          description: appMeta.description,
          theme_color: '#0f172a',
          background_color: '#c5e6ff',
          display: 'standalone',
          start_url: './',
          scope: './',
          icons: [
            {
              src: './pwa-192x192.png',
              sizes: '192x192',
              type: 'image/png',
              purpose: 'any',
            },
            {
              src: './pwa-512x512.png',
              sizes: '512x512',
              type: 'image/png',
              purpose: 'any',
            },
            {
              src: './pwa-maskable-512x512.png',
              sizes: '512x512',
              type: 'image/png',
              purpose: 'maskable',
            },
          ],
        },
        workbox: {
          globPatterns: ['**/*.{js,css,html,ico,png,svg,woff,woff2}'],
          globIgnores: ['**/godot/**', '**/download/**'],
          navigateFallbackDenylist,
          runtimeCaching: [
            {
              urlPattern: /\/godot\/.*\.(?:js|wasm(?:\.gz)?|pck(?:\.gz)?)$/i,
              handler: 'NetworkFirst',
              options: {
                cacheName: 'godot-engine-cache',
                networkTimeoutSeconds: 5,
                expiration: {
                  maxEntries: 8,
                  maxAgeSeconds: 60 * 60 * 24 * 30,
                },
                cacheableResponse: {
                  statuses: [0, 200],
                },
              },
            },
            {
              urlPattern: /^https:\/\/fonts\.googleapis\.com\/.*/i,
              handler: 'CacheFirst',
              options: {
                cacheName: 'google-fonts-cache',
                expiration: {
                  maxEntries: 10,
                  maxAgeSeconds: 60 * 60 * 24 * 365,
                },
                cacheableResponse: {
                  statuses: [0, 200],
                },
              },
            },
            {
              urlPattern: /^https:\/\/fonts\.gstatic\.com\/.*/i,
              handler: 'CacheFirst',
              options: {
                cacheName: 'gstatic-fonts-cache',
                expiration: {
                  maxEntries: 10,
                  maxAgeSeconds: 60 * 60 * 24 * 365,
                },
                cacheableResponse: {
                  statuses: [0, 200],
                },
              },
            },
          ],
        },
        devOptions: {
          enabled: false,
        },
      }),
    ],
    resolve: {
      alias: {
        '@': path.resolve(import.meta.dirname, '.'),
        '@contracts': path.resolve(import.meta.dirname, 'tv-godot/assets/contracts'),
      },
    },
    build: {
      rollupOptions: {
        output: {
          manualChunks: (id) => {
            if (id.includes('node_modules/lucide-react')) return 'icons-vendor';
            return undefined;
          },
        },
      },
    },
    server: {
      host: '0.0.0.0',
      port: 3000,
      allowedHosts: true,
      hmr: process.env.DISABLE_HMR !== 'true',
      watch: process.env.DISABLE_HMR === 'true' ? null : {},
    },
    preview: {
      host: '0.0.0.0',
      port: 3000,
      allowedHosts: true,
    },
  };
});
