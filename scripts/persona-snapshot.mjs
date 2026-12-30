#!/usr/bin/env node
/**
 * Automated Stage 0 snapshot generator for `.personas/` panel runs.
 *
 * Builds a strictly factual, roadmap-blind `game-snapshot.md` from live
 * contracts and UI sources, and optionally captures headless Godot menu/scene
 * screenshots plus a short stitched `race_clip.mp4`.
 *
 * Works across:
 *   1. Local Docker (`playhouse-godot-android` via docker/godot-android/render-preview.sh)
 *   2. Native host with `xvfb-run` (godot or /tmp/godot-bin/godot)
 *   3. Local desktop display (`DISPLAY` / `WAYLAND_DISPLAY` + godot or /tmp/godot-bin/godot)
 *   4. Cloud sandboxes like Google AI Studio (`/tmp/localroot/xvfb-godot.sh` via scripts/setup-cloud-env.sh)
 *   5. Text-only fallback (`--no-media` or when no renderer is available)
 *
 * Usage:
 *   node scripts/persona-snapshot.mjs [--slug <name>] [--no-media] [--setup-cloud] [--backend auto|docker|native-xvfb|native-display|cloud|native|none]
 */

import fs from 'node:fs';
import path from 'node:path';
import { execFileSync, spawnSync } from 'node:child_process';

const REPO_ROOT = process.cwd();
const PERSONAS_DIR = path.join(REPO_ROOT, '.personas');
const ROSTER_DIR = path.join(PERSONAS_DIR, 'roster');
const SESSIONS_DIR = path.join(PERSONAS_DIR, 'sessions');
const REPORTS_DIR = path.join(PERSONAS_DIR, 'reports');
const CONTRACTS_DIR = path.join(REPO_ROOT, 'tv-godot/assets/contracts');
const CLOUD_WRAPPER = path.join(process.env.GIS_LOCALROOT || '/tmp/localroot', 'xvfb-godot.sh');
const CLOUD_GODOT_BIN = path.join(process.env.GIS_GODOT_BIN_DIR || '/tmp/godot-bin', 'godot');

function parseArgs(argv) {
  const opts = {
    slug: 'panel',
    noMedia: false,
    setupCloud: false,
    backend: 'auto',
    raceFrames: 36,
    raceStepTicks: 15,
  };
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === '--no-media') {
      opts.noMedia = true;
    } else if (arg === '--setup-cloud') {
      opts.setupCloud = true;
    } else if (arg === '--slug' && argv[i + 1]) {
      opts.slug = argv[++i].toLowerCase().replace(/[^a-z0-9-]+/g, '-').replace(/^-|-$/g, '') || 'panel';
    } else if (arg === '--backend' && argv[i + 1]) {
      opts.backend = argv[++i];
    } else if (arg === '--race-frames' && argv[i + 1]) {
      opts.raceFrames = Math.max(0, Number.parseInt(argv[++i], 10) || 0);
    } else if (arg === '-h' || arg === '--help') {
      printHelp();
      process.exit(0);
    } else {
      console.error(`Unknown argument: ${arg}`);
      process.exit(1);
    }
  }
  return opts;
}

function printHelp() {
  console.log(
    [
      'Usage: node scripts/persona-snapshot.mjs [options]',
      '',
      'Options:',
      '  --slug <name>          Session suffix (default: panel)',
      '  --no-media             Skip headless Godot screenshot & race clip capture',
      '  --setup-cloud          Run scripts/setup-cloud-env.sh if cloud Xvfb wrapper is missing',
      '  --backend <mode>       auto | docker | native-xvfb | native-display | cloud | native | none (default: auto)',
      '  --race-frames <n>      Number of race keyframes to capture (default: 36, 0 to skip video)',
      '  -h, --help             Show this help message',
    ].join('\n'),
  );
}

function cmdExists(bin) {
  const res = spawnSync('which', [bin], { stdio: 'ignore' });
  return res.status === 0;
}

function safeExec(bin, args, cwd = REPO_ROOT) {
  try {
    return execFileSync(bin, args, { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
  } catch {
    return '';
  }
}

function hasDockerImage(imageName) {
  if (!cmdExists('docker')) return false;
  const out = safeExec('docker', ['images', '-q', imageName]);
  return out.length > 0;
}

function detectHostEnv() {
  const detectScript = path.join(REPO_ROOT, 'scripts/detect-env.sh');
  if (fs.existsSync(detectScript)) {
    const out = safeExec('bash', [detectScript, '--json']);
    if (out) {
      try {
        return JSON.parse(out);
      } catch {
        // Fall through to manual fallback below
      }
    }
  }
  const hasDisplay = Boolean(process.env.DISPLAY || process.env.WAYLAND_DISPLAY);
  const imageName = process.env.PLAYHOUSE_GODOT_IMAGE || 'playhouse-godot-android';
  const dockerRunning = hasDockerImage(imageName);
  return {
    PLAYHOUSE_ENV: 'local',
    PLAYHOUSE_DOCKER: dockerRunning ? 'running' : cmdExists('docker') ? 'stopped' : 'missing',
    PLAYHOUSE_GODOT_PIPELINE: dockerRunning ? 'docker' : 'gis-godot',
    PLAYHOUSE_RENDER_BACKEND: dockerRunning
      ? 'docker'
      : cmdExists('xvfb-run') && (cmdExists('godot') || fs.existsSync(CLOUD_GODOT_BIN))
        ? 'native-xvfb'
        : hasDisplay && (cmdExists('godot') || fs.existsSync(CLOUD_GODOT_BIN))
          ? 'native-display'
          : fs.existsSync(CLOUD_WRAPPER)
            ? 'cloud-xvfb'
            : 'none',
    PLAYHOUSE_DISTRO_FAMILY: fs.existsSync('/var/lib/dpkg/status') ? 'debian' : 'other',
  };
}

function resolveGodotBin() {
  if (cmdExists('godot')) return 'godot';
  if (fs.existsSync(CLOUD_GODOT_BIN)) return CLOUD_GODOT_BIN;
  return null;
}

function detectBackend(opts, envInfo) {
  if (opts.noMedia || opts.backend === 'none') return 'none';
  if (opts.backend !== 'auto') {
    return opts.backend === 'native' ? 'native-xvfb' : opts.backend;
  }

  const detected = envInfo.PLAYHOUSE_RENDER_BACKEND;
  if (detected === 'docker') return 'docker';
  if (detected === 'native-xvfb') return 'native-xvfb';
  if (detected === 'native-display') return 'native-display';
  if (detected === 'cloud-xvfb') return 'cloud';

  if (opts.setupCloud) {
    if (envInfo.PLAYHOUSE_DISTRO_FAMILY === 'debian') return 'cloud';
    if (envInfo.PLAYHOUSE_ENV === 'local' && (process.env.DISPLAY || process.env.WAYLAND_DISPLAY)) {
      return 'native-display';
    }
  }
  return 'none';
}

function formatDateStamp(now = new Date()) {
  const yyyy = now.getFullYear();
  const mm = String(now.getMonth() + 1).padStart(2, '0');
  const dd = String(now.getDate()).padStart(2, '0');
  const hh = String(now.getHours()).padStart(2, '0');
  const min = String(now.getMinutes()).padStart(2, '0');
  return { date: `${yyyy}-${mm}-${dd}`, time: `${hh}${min}` };
}

function readJson(filePath) {
  return JSON.parse(fs.readFileSync(filePath, 'utf8'));
}

function listRosterFiles() {
  if (!fs.existsSync(ROSTER_DIR)) return [];
  return fs
    .readdirSync(ROSTER_DIR)
    .filter((f) => f.endsWith('.md'))
    .sort()
    .map((f) => path.posix.join('.personas/roster', f));
}

function safeRm(targetPath) {
  try {
    fs.rmSync(targetPath, { recursive: true, force: true });
  } catch {
    // Ignore permission errors on root-owned Docker temp folders inside gitignored `.temp/`.
  }
}

function runDockerCapture(mediaDir) {
  const tempCaptureDir = path.join(REPO_ROOT, '.temp/previews/persona-snapshot');
  safeRm(tempCaptureDir);

  const res = spawnSync(
    'bash',
    ['docker/godot-android/render-preview.sh', 'res://tests/capture_persona_snapshot.gd'],
    { cwd: REPO_ROOT, stdio: 'inherit', env: process.env },
  );
  if (res.status !== 0 || !fs.existsSync(tempCaptureDir)) {
    return { ok: false, note: `Docker capture failed (exit=${res.status ?? 'unknown'}).` };
  }
  copyDirContents(tempCaptureDir, mediaDir);
  safeRm(tempCaptureDir);
  return { ok: true, note: 'Captured via Docker (playhouse-godot-android).' };
}

function runCloudCapture(mediaDir, opts) {
  if (!fs.existsSync(CLOUD_WRAPPER)) {
    if (!opts.setupCloud) {
      return {
        ok: false,
        note: `Cloud wrapper missing at ${CLOUD_WRAPPER}. Re-run with --setup-cloud or run 'bash scripts/setup-cloud-env.sh'.`,
      };
    }
    const setupRes = spawnSync('bash', ['scripts/setup-cloud-env.sh'], {
      cwd: REPO_ROOT,
      stdio: 'inherit',
    });
    if (setupRes.status !== 0 || !fs.existsSync(CLOUD_WRAPPER)) {
      return { ok: false, note: 'Cloud environment bootstrap failed.' };
    }
  }

  const env = {
    ...process.env,
    PLAYHOUSE_SNAPSHOT_DIR: mediaDir,
    PLAYHOUSE_RACE_FRAMES: String(opts.raceFrames),
    PLAYHOUSE_RACE_STEP_TICKS: String(opts.raceStepTicks),
    GIS_XVFB_RES: process.env.GIS_XVFB_RES || '1280x720',
  };

  // Safely guard desktop GDExtension, import, and run via cloud Xvfb + Mesa OpenGL3 wrapper
  const shellCmd = [
    'set -euo pipefail',
    'source docker/godot-android/gdext-guard.sh',
    'trap "playhouse_restore_stream_gdext" EXIT',
    'playhouse_disable_stream_gdext tv-godot',
    `"${CLOUD_GODOT_BIN}" --headless --path tv-godot --import`,
    `"${CLOUD_WRAPPER}" --path tv-godot --script res://tests/capture_persona_snapshot.gd`,
  ].join('\n');

  const res = spawnSync('bash', ['-c', shellCmd], { cwd: REPO_ROOT, stdio: 'inherit', env });
  if (res.status !== 0) {
    return { ok: false, note: `Cloud Xvfb capture failed (exit=${res.status ?? 'unknown'}).` };
  }
  return { ok: true, note: `Captured via cloud Xvfb/OpenGL3 wrapper (${CLOUD_WRAPPER}).` };
}

function runNativeCapture(mediaDir, opts, useXvfb = true) {
  const godotBin = resolveGodotBin();
  if (!godotBin) {
    return {
      ok: false,
      note: `Godot binary not found (checked PATH 'godot' and ${CLOUD_GODOT_BIN}). Run './scripts/gis-godot.sh setup' or start Docker.`,
    };
  }
  if (useXvfb && !cmdExists('xvfb-run')) {
    return {
      ok: false,
      note: 'xvfb-run not found on host; use --backend native-display on a local desktop or start Docker.',
    };
  }

  const env = {
    ...process.env,
    PLAYHOUSE_SNAPSHOT_DIR: mediaDir,
    PLAYHOUSE_RACE_FRAMES: String(opts.raceFrames),
    PLAYHOUSE_RACE_STEP_TICKS: String(opts.raceStepTicks),
  };
  const renderCmd = useXvfb
    ? `xvfb-run -a -s "-screen 0 1280x720x24" "${godotBin}" --audio-driver Dummy --path tv-godot --script res://tests/capture_persona_snapshot.gd`
    : `"${godotBin}" --audio-driver Dummy --resolution 1280x720 --path tv-godot --script res://tests/capture_persona_snapshot.gd`;
  const shellCmd = [
    'set -euo pipefail',
    'source docker/godot-android/gdext-guard.sh',
    'trap "playhouse_restore_stream_gdext" EXIT',
    'playhouse_disable_stream_gdext tv-godot',
    `"${godotBin}" --headless --path tv-godot --import`,
    renderCmd,
  ].join('\n');

  const res = spawnSync('bash', ['-c', shellCmd], { cwd: REPO_ROOT, stdio: 'inherit', env });
  const modeLabel = useXvfb ? 'native host Godot + xvfb-run' : 'native local display Godot';
  if (res.status !== 0) {
    return { ok: false, note: `Capture failed via ${modeLabel} (exit=${res.status ?? 'unknown'}).` };
  }
  return { ok: true, note: `Captured via ${modeLabel} (${godotBin}).` };
}

function copyDirContents(srcDir, dstDir) {
  fs.mkdirSync(dstDir, { recursive: true });
  for (const entry of fs.readdirSync(srcDir, { withFileTypes: true })) {
    const src = path.join(srcDir, entry.name);
    const dst = path.join(dstDir, entry.name);
    if (entry.isDirectory()) {
      copyDirContents(src, dst);
    } else {
      fs.copyFileSync(src, dst);
    }
  }
}

function assembleRaceClip(mediaDir) {
  const framesDir = path.join(mediaDir, 'race_frames');
  if (!fs.existsSync(framesDir)) return { video: null, keyframes: [] };

  const frames = fs
    .readdirSync(framesDir)
    .filter((f) => f.endsWith('.png'))
    .sort();
  if (frames.length === 0) return { video: null, keyframes: [] };

  const mp4Path = path.join(mediaDir, 'race_clip.mp4');
  if (cmdExists('ffmpeg')) {
    const res = spawnSync(
      'ffmpeg',
      [
        '-y',
        '-framerate',
        '4',
        '-i',
        path.join(framesDir, 'frame_%03d.png'),
        '-vf',
        'scale=960:-2',
        '-c:v',
        'libx264',
        '-pix_fmt',
        'yuv420p',
        '-movflags',
        '+faststart',
        mp4Path,
      ],
      { stdio: 'pipe' },
    );
    if (res.status === 0 && fs.existsSync(mp4Path) && fs.statSync(mp4Path).size > 0) {
      fs.rmSync(framesDir, { recursive: true, force: true });
      return { video: mp4Path, keyframes: [] };
    }
  }

  // Fallback when ffmpeg is unavailable: keep 6 evenly-spaced keyframes for direct image inspection
  const keepIndices = new Set();
  const desired = Math.min(6, frames.length);
  for (let i = 0; i < desired; i += 1) {
    keepIndices.add(Math.round((i * (frames.length - 1)) / Math.max(1, desired - 1)));
  }
  const kept = [];
  frames.forEach((f, idx) => {
    const full = path.join(framesDir, f);
    if (keepIndices.has(idx)) {
      kept.push(full);
    } else {
      fs.unlinkSync(full);
    }
  });
  return { video: null, keyframes: kept };
}

function summarizeList(items, formatter) {
  return items.map((item) => `- ${formatter(item)}`).join('\n');
}

function extractUiSurfaceSummary() {
  const deckPath = path.join(REPO_ROOT, 'tv-godot/src/ui/host/toybox_deck.gd');
  let deckTabs = ['Scenes', 'Events', 'Worlds', 'Car Packs', 'Tracks', 'Look & Feel'];
  if (fs.existsSync(deckPath)) {
    const text = fs.readFileSync(deckPath, 'utf8');
    const matches = [...text.matchAll(/"label":\s*"([^"]+)"/g)].map((m) => m[1]);
    if (matches.length > 0) deckTabs = matches;
  }

  const remotePath = path.join(REPO_ROOT, 'contracts/remote-protocol.md');
  let remoteBullets = [];
  if (fs.existsSync(remotePath)) {
    const text = fs.readFileSync(remotePath, 'utf8');
    const cmdMatches = [...text.matchAll(/^[-*]\s+`([a-zA-Z0-9_]+)`[^\n]*/gm)].slice(0, 14);
    remoteBullets = cmdMatches.map((m) => m[0]);
  }

  return { deckTabs, remoteBullets };
}

function buildSnapshotMarkdown({ sessionId, gitSha, gitBranch, captureStatus, mediaDir, videoResult }) {
  // Strictly load shipped contracts ONLY; never read `.planning/` or `catalog.authoring`.
  const catalog = readJson(path.join(CONTRACTS_DIR, 'scene-catalog.json'));
  const builtins = readJson(path.join(CONTRACTS_DIR, 'builtin-scenes.json'));
  const { deckTabs, remoteBullets } = extractUiSurfaceSummary();

  const screenshots = fs.existsSync(mediaDir)
    ? fs
        .readdirSync(mediaDir)
        .filter((f) => f.endsWith('.png'))
        .sort()
    : [];

  const relSession = path.posix.join('.personas/sessions', sessionId);
  const mediaLines = [];
  if (screenshots.length > 0) {
    mediaLines.push('### Captured Screenshots');
    for (const file of screenshots) {
      mediaLines.push(`- \`${relSession}/media/${file}\``);
    }
  }
  if (videoResult.video) {
    mediaLines.push('', '### Captured Race Video', `- \`${relSession}/media/race_clip.mp4\` (~9s live simulation sample, 4 FPS)`);
  } else if (videoResult.keyframes.length > 0) {
    mediaLines.push('', '### Captured Race Keyframes (ffmpeg unavailable)');
    for (const kf of videoResult.keyframes) {
      mediaLines.push(`- \`${relSession}/media/race_frames/${path.basename(kf)}\``);
    }
  }
  if (mediaLines.length === 0) {
    mediaLines.push('_No visual captures attached in this run (text-only snapshot)._');
  }

  const sections = [
    `# Playhouse — Factual State Snapshot (${sessionId})`,
    '',
    '> **Neutrality notice:** Auto-generated solely from shipped contracts, built-in scenes, live UI surfaces, and headless captures. Contains **zero** roadmap items, backlog entries, or planned features.',
    '',
    `- **Generated:** ${new Date().toISOString()}`,
    `- **Git Commit:** \`${gitSha || 'unknown'}\` (branch: \`${gitBranch || 'unknown'}\`)`,
    `- **Visual Capture:** ${captureStatus.note}`,
    '',
    '## 1. Product Overview & Platforms Today',
    'Playhouse is a 3D toy-car track simulation & living-room spectator/sandbox experience powered by a single Godot 4.4 3D engine (`tv-godot/`) with a lightweight React/TypeScript Web PWA shell (`src/`) and a thin Android Receiver app (`apps/android-receiver/`).',
    '',
    '### Current Entry Points & Device Flows',
    '- **Web Portal (`/`):** Lightweight landing hub (no 3D engine download) letting users launch Play in Browser, open the Phone Remote, or open the Web Stream Receiver.',
    '- **Web Host (`/?play`):** Downloads and boots the Godot 4.4 WebAssembly/WebGL2 build directly with the unified in-engine `HostUiShell`.',
    '- **Phone Remote (`/?remote=CODE`):** Zero-Godot mobile web remote that pairs with a running TV/PC/Web Host via a room code or QR scan to switch scenes, control playback/camera, and trigger actions from a phone.',
    '- **Web Stream Receiver (`/?watch`):** Zero-Godot browser video/audio viewer for receiving a live LAN/WebRTC stream from a native PC Host.',
    '- **Native Linux PC Host:** High-performance desktop Godot host with optional LAN video/audio streaming to thin receivers.',
    '- **Android TV APK:** Native standalone Godot host built for Android TV D-pad remotes.',
    '- **Thin Android Receiver APK:** Lightweight Kotlin viewer (no 3D engine) receiving streamed video/audio from a PC Host.',
    '',
    '## 2. In-Engine Host UI Surfaces (Unified across Web, PC & Android TV)',
    '- **Play View & HUD (`SURFACE_PLAY`):** Live 3D track immediately running on launch with an auto-hiding bottom Play HUD (pause/play, speed/camera, next/restart, Toybox Deck, Settings, clean-view toggle, record popover; optional Design Studio shortcut only when explicitly enabled in Settings).',
    `- **Toybox Deck (\`SURFACE_TOYBOX_DECK\`):** Full-height playful Simple Mode overlay with ${deckTabs.length} tabs: **${deckTabs.join('**, **')}** — plus a "Surprise Mix" randomizer and community scene/pack browsing.`,
    '- **Design Studio (`SURFACE_DESIGN_STUDIO`):** Advanced parameter drawer (track element counts, physics sliders, visual/lighting sliders, custom camera). **Hidden by default** until enabled via a toggle in Settings.',
    '- **Garage (`SURFACE_GARAGE`):** Vehicle visual customizer (chassis, paint, livery, wheels, wheel size, emergency gear).',
    '- **Settings & Pairing (`SURFACE_SETTINGS` / `SURFACE_QR_PAIRING`):** Display/audio/performance options, Design Studio toggle, LAN streaming controls, and QR/room-code remote pairing.',
    '',
    '## 3. Shipped Built-In Scenes (' + builtins.builtinScenes.length + ')',
    summarizeList(
      builtins.builtinScenes,
      (s) =>
        `**${s.name}** (\`${s.id}\`) — ${s.description || 'No description'} *(Stage: ${s.stage?.id}/${s.stage?.lighting}, Track: ${s.track?.id}/${s.track?.style}, Event: ${s.event?.id}, Finale: ${s.finale?.id})*`,
    ),
    '',
    '## 4. Shipped Content Catalog (Live Only — Backlog Excluded)',
    '',
    `### Stages / Worlds (${catalog.stages.length})`,
    summarizeList(
      catalog.stages,
      (s) => `**${s.name}** (\`${s.id}\`, ${s.category}) — default lighting: ${s.defaultLighting}; capabilities: ${(s.capabilities || []).join(', ')}`,
    ),
    '',
    `### Track Types (${catalog.trackTypes.length}) & Topologies (${catalog.topologies.length})`,
    summarizeList(
      catalog.trackTypes,
      (t) =>
        `**${t.name}** (\`${t.id}\`) — ${t.subtitle || ''}; supported hazards: ${(t.supportedHazards || []).join(', ')}`,
    ),
    summarizeList(
      catalog.topologies,
      (t) => `Topology **${t.name}** (\`${t.id}\`) — ${t.description || ''}`,
    ),
    '',
    `### Track Styles (${catalog.trackStyles.length})`,
    summarizeList(catalog.trackStyles, (s) => `**${s.name}** (\`${s.id}\`) — ${s.subtitle || ''}`),
    '',
    `### Events / Game Modes (${catalog.events.length})`,
    summarizeList(
      catalog.events,
      (e) => {
        const details = [
          e.topology ? `topology: ${e.topology}` : null,
          e.scoring ? `scoring: ${e.scoring}` : null,
          e.takeoff ? `start: ${e.takeoff}` : null,
          e.supportsManualDrive ? 'manual drive supported' : 'spectator only',
          Array.isArray(e.tags) && e.tags.length > 0 ? `tags: ${e.tags.join(', ')}` : null,
        ].filter(Boolean);
        return `**${e.name}** (\`${e.id}\`) — ${details.join('; ')}`;
      },
    ),
    '',
    `### Finales (${catalog.finales.length})`,
    summarizeList(
      catalog.finales,
      (f) => {
        const details = [
          f.tier ? `tier: ${f.tier}` : null,
          Array.isArray(f.traits) && f.traits.length > 0 ? `traits: ${f.traits.join(', ')}` : null,
          f.nativeCapability ? `native: ${f.nativeCapability}` : null,
        ].filter(Boolean);
        return details.length > 0
          ? `**${f.name}** (\`${f.id}\`) — ${details.join('; ')}`
          : `**${f.name}** (\`${f.id}\`)`;
      },
    ),
    '',
    `### Vehicles, Fleets & Toy Boxes`,
    `- **Chassis (${catalog.chassis.length}):** ${catalog.chassis.map((c) => `${c.name} (\`${c.id}\`)`).join(', ')}`,
    `- **AI Roles (${catalog.aiRoles.length}):** ${catalog.aiRoles.map((r) => `${r.name || r.id}`).join(', ')}`,
    `- **Fleets (${catalog.fleets.length}):** ${catalog.fleets.map((f) => f.name).join(', ')}`,
    `- **Toy Box Presets (${catalog.toyBoxes.length}):** ${catalog.toyBoxes.map((tb) => tb.name).join(', ')}`,
    `- **Car Sizes (${catalog.carSizeBuckets.length}):** ${catalog.carSizeBuckets.map((b) => b.name || b.id).join(', ')}`,
    `- **Customization Options:** ${catalog.carOptions?.liveries?.length || 0} liveries, ${catalog.carOptions?.wheels?.length || 0} wheel types, ${catalog.carOptions?.emergencyGear?.length || 0} emergency gear types`,
    '',
    `### Look, Sound & Physics Profiles`,
    `- **Look Themes (${catalog.lookThemes.length}):** ${catalog.lookThemes.map((l) => l.name).join(', ')}`,
    `- **Sound Packs (${catalog.soundPacks.length}):** ${catalog.soundPacks.map((s) => s.name).join(', ')}`,
    `- **Physics Profiles (${catalog.physicsProfiles.length}):** ${catalog.physicsProfiles.map((p) => p.name).join(', ')}`,
    '',
  ];

  if (remoteBullets.length > 0) {
    sections.push('## 5. Phone Remote Protocol Highlights', ...remoteBullets, '');
  }

  sections.push('## 6. Visual Media Pack', ...mediaLines, '');
  return sections.join('\n');
}

function main() {
  const opts = parseArgs(process.argv.slice(2));
  const { date, time } = formatDateStamp();
  const sessionId = `${date}-${time}-${opts.slug}`;
  const sessionDir = path.join(SESSIONS_DIR, sessionId);
  const mediaDir = path.join(sessionDir, 'media');
  const soloDir = path.join(sessionDir, 'solo');

  fs.mkdirSync(mediaDir, { recursive: true });
  fs.mkdirSync(soloDir, { recursive: true });
  fs.mkdirSync(REPORTS_DIR, { recursive: true });

  const envInfo = detectHostEnv();
  const backend = detectBackend(opts, envInfo);
  let captureStatus = { ok: false, note: 'Skipped (--no-media or no renderer detected).' };
  if (backend === 'docker') {
    captureStatus = runDockerCapture(mediaDir);
  } else if (backend === 'cloud') {
    captureStatus = runCloudCapture(mediaDir, opts);
  } else if (backend === 'native-xvfb' || backend === 'native') {
    captureStatus = runNativeCapture(mediaDir, opts, true);
  } else if (backend === 'native-display') {
    captureStatus = runNativeCapture(mediaDir, opts, false);
  }

  const videoResult = captureStatus.ok ? assembleRaceClip(mediaDir) : { video: null, keyframes: [] };
  const gitSha = safeExec('git', ['rev-parse', '--short', 'HEAD']);
  const gitBranch = safeExec('git', ['rev-parse', '--abbrev-ref', 'HEAD']);

  const snapshotMd = buildSnapshotMarkdown({
    sessionId,
    gitSha,
    gitBranch,
    captureStatus,
    mediaDir,
    videoResult,
  });

  const snapshotPath = path.join(sessionDir, 'game-snapshot.md');
  fs.writeFileSync(snapshotPath, snapshotMd, 'utf8');

  const screenshots = fs
    .readdirSync(mediaDir)
    .filter((f) => f.endsWith('.png'))
    .sort()
    .map((f) => path.posix.join('.personas/sessions', sessionId, 'media', f));

  const manifest = {
    sessionId,
    createdAt: new Date().toISOString(),
    gitSha,
    gitBranch,
    hostEnv: envInfo.PLAYHOUSE_ENV,
    dockerState: envInfo.PLAYHOUSE_DOCKER,
    backend,
    captureOk: captureStatus.ok,
    captureNote: captureStatus.note,
    roster: listRosterFiles(),
    snapshotPath: path.posix.join('.personas/sessions', sessionId, 'game-snapshot.md'),
    visualWalkthroughPath: path.posix.join('.personas/sessions', sessionId, 'visual-walkthrough.md'),
    soloDir: path.posix.join('.personas/sessions', sessionId, 'solo'),
    debatePath: path.posix.join('.personas/sessions', sessionId, 'debate.md'),
    reportPath: path.posix.join('.personas/reports', `${date}-${opts.slug}-top5.md`),
    media: {
      screenshots,
      raceVideo: videoResult.video
        ? path.posix.join('.personas/sessions', sessionId, 'media', path.basename(videoResult.video))
        : null,
      raceKeyframes: videoResult.keyframes.map((kf) =>
        path.posix.join('.personas/sessions', sessionId, 'media/race_frames', path.basename(kf)),
      ),
    },
  };

  const manifestPath = path.join(sessionDir, 'manifest.json');
  fs.writeFileSync(manifestPath, JSON.stringify(manifest, null, 2) + '\n', 'utf8');

  console.log(JSON.stringify(manifest, null, 2));
}

main();
