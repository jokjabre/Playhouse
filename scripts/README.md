# Playhouse Scripts Glossary

Quick reference for all scripts in `scripts/`, companion Docker harness wrappers in `docker/godot-android/`, root `npm` scripts, and the consolidated `.temp/` output layout.

## Quick Reference (`scripts/`)

| Script | Purpose | Environment |
|---|---|---|
| [`verify.sh`](#verifysh) | Single-command test, parity & build runner with 1-line stdout and `.temp/logs/verify.log` | Docker or `gis-godot.sh` |
| [`rebuild`](#rebuild) | Rebuild and optionally launch Web App, Linux PC Host, and Android Receiver APK | Docker |
| [`run-local`](#run-local) | Build & serve the Web App locally (with optional Android TV APK & tests) | Docker |
| [`check-parity.mjs`](#check-paritymjs) | Verify cross-runtime contract, schema, and instruction-doc parity (`v6`) | Node.js |
| [`persona-snapshot.mjs`](#persona-snapshotmjs) | Auto-generate roadmap-blind game snapshot + headless screenshots/race clip for `.personas/` panels | Node.js + Docker / Cloud Xvfb / None |
| [`detect-env.sh`](#detect-envsh) | Detect `PLAYHOUSE_ENV` (`local \| ci \| cloud`), `PLAYHOUSE_DOCKER`, pipeline & render backend | Bash |
| [`gis-godot.sh`](#gis-godotsh) | Ephemeral `/tmp` Godot 4.4.1 runner for cloud sandboxes & local hosts when Docker is stopped | Linux |
| [`setup-cloud-env.sh`](#setup-cloud-envsh) | Bootstrap Xvfb + Mesa OpenGL3/Vulkan + Godot in `/tmp/localroot` | Debian cloud sandbox |
| [`generate-android-keystore.sh`](#generate-android-keystoresh) | Generate a persistent PKCS12 Android release keystore outside the repo | JDK `keytool` or Docker |

---

## Script Details

### `verify.sh`
Runs selected tests, parity checks, and builds silently. Prints **one** summary line (`PASS`/`FAIL`) to stdout and overwrites `.temp/logs/verify.log` with a summary table, failure highlights (including hidden Godot `SCRIPT ERROR` / `Parse Error` lines even when exit code is `0`), and full step logs.

```bash
./scripts/verify.sh             # Default: PWA lint/test/build + parity + Godot tests + Web export (+ Linux Host if image exists)
./scripts/verify.sh --quick     # Fast tests & parity only (alias: --tests)
./scripts/verify.sh --pwa       # PWA lint, test, build, and parity
./scripts/verify.sh --godot     # Godot headless tests + Web export (add --host for Linux PC Host)
./scripts/verify.sh --all       # Everything including Linux PC Host & Android Receiver APK
```

| Flag | Description |
|---|---|
| `--quick`, `--tests` | Run `pwa-lint`, `pwa-test`, `parity`, `godot-tests` (no builds) |
| `--pwa` | Run `pwa-lint`, `pwa-test`, `pwa-build`, `parity` |
| `--godot` | Run `godot-tests`, `web-export` (combine with `--host` for `linux-host`) |
| `--host` / `--no-host` | Explicitly include or skip `linux-host` |
| `--receiver` | Include `receiver-apk` build |
| `--all` | Include all steps (`linux-host` + `receiver-apk` included) |
| `--fail-fast` | Stop immediately after the first failed step |
| `--log <path>` | Override log file path (default: `.temp/logs/verify.log`) |
| `-h`, `--help` | Show usage |

---

### `rebuild`
Rebuilds all three Phase 1 targets by default:
1. Web App (`public/godot/` + `.temp/dist/`)
2. Linux PC Host (`.temp/build/linux-host/` + `.temp/artifacts/playhouse-host-linux-x86_64.tar.gz`)
3. Android Receiver APK (`.temp/artifacts/playhouse-receiver.apk`)

```bash
./scripts/rebuild                               # Rebuild all 3 targets
./scripts/rebuild --run-host --run-web          # Rebuild and launch native host + browser
./scripts/rebuild --no-build --run-host         # Launch existing Linux PC Host without rebuilding
./scripts/rebuild --skip-receiver --run-web     # Skip APK and serve Web App on :3000
./scripts/rebuild --install-receiver            # Install APK onto connected adb device(s)
```

| Flag | Description |
|---|---|
| `--run-web` | Open Web App in browser (`:9480` with `--run-host`, otherwise Vite on `:3000`) |
| `--run-host` | Start native Linux PC Host (`.temp/build/linux-host/run-playhouse-host.sh`) |
| `--install-receiver` | Install `.temp/artifacts/playhouse-receiver.apk` via `adb` |
| `--no-build` | Skip all builds (combine with `--run-*` / `--install-receiver`) |
| `--skip-web` | Skip rebuilding the Web App |
| `--skip-host` | Skip rebuilding the Linux PC Host |
| `--skip-receiver` | Skip rebuilding the Android Receiver APK |
| `--headless` | Pass `--headless` to the Linux PC Host with `--run-host` |
| `--port <port>` | Port for standalone `--run-web` Vite server (default: `3000`) |
| `--no-open` | Do not automatically open the browser |
| `-h`, `--help` | Show usage |

---

### `run-local`
Builds the Docker image (if needed), Godot Web export, and starts a local Vite dev or preview server.

```bash
./scripts/run-local                    # Build Web export + start Vite dev server
./scripts/run-local --release          # Build .temp/dist/ + serve via vite preview
./scripts/run-local --with-apk         # Also build .temp/artifacts/playhouse-tv.apk
./scripts/run-local --with-tests       # Run Godot tests, TS lint, and Node tests
./scripts/run-local --no-build         # Skip Docker builds and start server immediately
```

| Flag | Description |
|---|---|
| `--port <port>` | Local web server port (default: `3000`) |
| `--release` | Build `.temp/dist/` and serve with `vite preview` |
| `--dev` | Serve with Vite dev server + HMR (default) |
| `--with-apk` | Also build `.temp/artifacts/playhouse-tv.apk` via Docker |
| `--with-tests` | Run Godot GDScript tests, `npm run lint`, and `npm test` |
| `--no-build` | Skip Docker builds |
| `--rebuild-image` | Force rebuild of `playhouse-godot-android` Docker image |
| `--no-open` | Do not automatically open the browser |
| `-h`, `--help` | Show usage |

---

### `check-parity.mjs`
Validates cross-runtime `v6` contract alignment across `tv-godot/assets/contracts/`, TypeScript types/storage, GDScript enums, and Markdown instruction file references.

```bash
node scripts/check-parity.mjs
```

---

### `persona-snapshot.mjs`
Builds a roadmap-blind factual `game-snapshot.md` from live contracts and UI surfaces under `.personas/sessions/<id>/` (gitignored), and optionally renders headless Godot screenshots plus a stitched `race_clip.mp4` via `tv-godot/tests/capture_persona_snapshot.gd`. Auto-detects Docker (`playhouse-godot-android`), cloud sandboxes (`/tmp/localroot/xvfb-godot.sh` from `scripts/setup-cloud-env.sh`), native Godot, or text-only fallback.

```bash
node scripts/persona-snapshot.mjs --slug baseline                 # Auto-detect renderer + capture media
node scripts/persona-snapshot.mjs --slug cloud --setup-cloud      # Bootstrap cloud Xvfb/OpenGL3 + capture
node scripts/persona-snapshot.mjs --slug quick --no-media         # Fast text-only snapshot
```

---

### `detect-env.sh`
Deterministically separates host environment (`PLAYHOUSE_ENV`: `local | ci | cloud`) from Docker daemon state (`PLAYHOUSE_DOCKER`: `running | stopped | missing`), and reports `PLAYHOUSE_GODOT_PIPELINE`, `PLAYHOUSE_RENDER_BACKEND`, and `PLAYHOUSE_DISTRO_FAMILY`.

```bash
./scripts/detect-env.sh                      # KEY=value lines
./scripts/detect-env.sh --json               # JSON object
./scripts/detect-env.sh --value PLAYHOUSE_ENV
```

---

### `gis-godot.sh`
Zero-clash Godot `4.4.1-stable` runner for Linux sandboxes without Docker. Stores binaries and Web templates strictly under `/tmp` (`GIS_GODOT_BIN_DIR`, `GIS_GODOT_XDG_DATA_HOME`).

```bash
./scripts/gis-godot.sh setup       # Download Godot 4.4.1 binary + Web templates to /tmp
./scripts/gis-godot.sh test        # Run headless tv-godot test suite
./scripts/gis-godot.sh build-web   # Export Web release to public/godot/
```

---

### `setup-cloud-env.sh`
Idempotent non-root bootstrap for Debian Bookworm sandboxes. Installs Xvfb, Mesa OpenGL3 (`llvmpipe`), and Vulkan (`lavapipe`) into `/tmp/localroot` and generates `/tmp/localroot/xvfb-godot.sh`.

```bash
bash scripts/setup-cloud-env.sh              # Install missing tools
bash scripts/setup-cloud-env.sh --with-web   # Also ensure Godot Web export templates
bash scripts/setup-cloud-env.sh --force      # Reinstall /tmp/localroot packages
bash scripts/setup-cloud-env.sh --check      # Report readiness without installing
```

---

### `generate-android-keystore.sh`
Generates a persistent PKCS12 Android release signing keystore **outside** the repo (`~/.playhouse-android/playhouse-release.jks`) and prints the 4 GitHub Actions secrets required for in-place APK updates.

```bash
./scripts/generate-android-keystore.sh                          # Default path & alias
./scripts/generate-android-keystore.sh <output-path> [alias]    # Custom path and alias
```

---

## Companion Docker Wrappers (`docker/godot-android/`)

All wrappers auto-execute inside Docker when `godot`/toolchain is not installed on the host.

| Script | Purpose | Key Output |
|---|---|---|
| `run-tests.sh` | Run headless `tv-godot` GDScript test suite | stdout summary |
| `render-preview.sh` | Render Xvfb + Vulkan preview PNGs via `capture_previews.gd` | `.temp/previews/*.png` |
| `build-web.sh` | Export single-threaded Godot Web release | `public/godot/playhouse.*` |
| `build-linux-host.sh` | Compile `playhouse_stream` C++ GDExtension, run `ctest`, export & bundle Linux host | `.temp/build/linux-host/`, `.temp/artifacts/playhouse-host-linux-x86_64.tar.gz` |
| `build-apk.sh` | Export signed Android TV APK | `.temp/artifacts/playhouse-tv*.apk` |
| `build-receiver-apk.sh` | Build signed universal 32/64-bit Kotlin Android Receiver APK | `.temp/artifacts/playhouse-receiver.apk` |
| `build-templates.sh` | Compile optional stripped Godot 4.4.1 Web/Android templates | `docker/godot-android/.stripped-templates/` |
| `gdext-guard.sh` | Sourced helper disabling/restoring desktop `playhouse_stream` GDExtension in non-PC-Host runs | — |

---

## Root `npm` Scripts (`package.json`)

| Command | Action |
|---|---|
| `npm run dev` | Start Vite dev server on `:3000` |
| `npm run build` | Build production PWA bundle into `.temp/dist/` |
| `npm run preview` | Serve `.temp/dist/` locally via Vite preview |
| `npm run lint` | Run `tsc --noEmit` |
| `npm test` | Run Node/TSX unit tests (`scenes`, `carSlotResolver`, `firestoreRest`, `streamProtocol`) |
| `npm run verify` | Run `bash scripts/verify.sh` |
| `npm run clean` | Delete `.temp/dist/` |
| `npm run clean:temp` | Delete the entire `.temp/` directory |

---

## `.temp/` Output Layout (gitignored)

```text
.temp/
  artifacts/   # playhouse-tv*.apk (+ .idsig), playhouse-receiver.apk, playhouse-host-linux-x86_64.tar.gz, web-*.tar.gz
  build/       # Unpacked staging dirs (linux-host/ with run-playhouse-host.sh)
  dist/        # Vite production PWA output (build.outDir)
  logs/        # verify.log (overwritten on every ./scripts/verify.sh run)
  previews/    # PNG screenshots from render-preview.sh
  site/        # Combined GitHub Pages site assembly (CI)
```

`.env*` files, `node_modules/`, `public/godot/`, and `tv-godot/.godot/` remain in their standard locations.
