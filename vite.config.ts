import tailwindcss from '@tailwindcss/vite';
import react from '@vitejs/plugin-react';
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { defineConfig, type Plugin } from 'vite';
import { VitePWA } from 'vite-plugin-pwa';

const GODOT_ASSET_MIME: Record<string, string> = {
  '.js': 'text/javascript; charset=utf-8',
  '.wasm': 'application/wasm',
  '.pck': 'application/octet-stream',
  '.html': 'text/html; charset=utf-8',
};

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

export default defineConfig(() => {
  return {
    base: './',
    plugins: [
      godotGzipStaticPlugin(),
      react(),
      tailwindcss(),
      VitePWA({
        registerType: 'autoUpdate',
        injectRegister: null,
        includeAssets: ['icon.svg', 'apple-touch-icon.png', 'pwa-192x192.png', 'pwa-512x512.png', 'pwa-maskable-512x512.png'],
        manifest: {
          id: './',
          name: 'Apex Die-Cast: Sky Coaster & Splash',
          short_name: 'ApexDieCast',
          description:
            'Open-sky 3D die-cast downhill gravity coaster simulator with vertical loops, sky jumps, and ocean splashdown.',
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
          globIgnores: ['**/godot/**'],
          navigateFallbackDenylist: [/\/godot\//],
          runtimeCaching: [
            {
              urlPattern: /\/godot\/.*\.(?:js|wasm|pck)$/i,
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
      allowedHosts: true,
      hmr: process.env.DISABLE_HMR !== 'true',
      watch: process.env.DISABLE_HMR === 'true' ? null : {},
    },
    preview: {
      allowedHosts: true,
    },
  };
});
