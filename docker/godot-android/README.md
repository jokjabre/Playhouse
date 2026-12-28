# Godot 4 + Android TV Docker Harness

Zero-host-install build, test, and preview environment for `tv-godot/`. Requires only **Docker** on the host.

## Included Toolchain

- **Godot `4.4.1-stable`** (`/usr/local/bin/godot`) + matching Android export templates (`/root/.local/share/godot/export_templates/4.4.1.stable/`)
- **OpenJDK 17** (`openjdk-17-jdk-headless`)
- **Android SDK** (`ANDROID_HOME=/opt/android-sdk`, `GODOT_ANDROID_SDK_PATH=/opt/android-sdk`): `platform-tools`, `platforms;android-34`, `build-tools;34.0.0`
- **Gradle `8.7`** on `PATH`
- **Headless 3D Rendering**: `xvfb` + Mesa `lavapipe` software Vulkan (`/usr/share/vulkan/icd.d/lvp_icd.x86_64.json`)

## Build the Image

```bash
docker build -t playhouse-godot-android docker/godot-android
```

Verify Godot is installed:

```bash
docker run --rm playhouse-godot-android godot --version
```

## Single-Line Usage (from repo root)

All helper scripts automatically invoke `docker run --rm --init` when `godot` is not installed on the host (keeping PID 1 off `xvfb-run`), or execute directly when already running inside the container. Note: if running `xvfb-run` directly via `docker run`, always pass `--init` so `Xvfb` does not run with `PPID=1`.

### Run Headless GDScript Tests

```bash
./docker/godot-android/run-tests.sh
```

### Render Headless PNG Previews

Uses Xvfb (`1280x720x24`) + Mesa `lavapipe` Vulkan by default and writes PNGs under `.temp/previews/`:

```bash
./docker/godot-android/render-preview.sh
```

Optional overrides:
- Custom preview script: `./docker/godot-android/render-preview.sh res://tests/my_preview.gd`
- Fallback OpenGL 3 renderer: `PREVIEW_RENDER_DRIVER=opengl3 ./docker/godot-android/render-preview.sh`

### Export Signed Android TV Release APK

Exports `/workspace/.temp/artifacts/playhouse-tv.apk` (under `.temp/artifacts/` at repo root on the host):

```bash
./docker/godot-android/build-apk.sh
```

Optional environment variables:
- **Release signing keystore** (if omitted, a temporary PKCS12 keystore is generated with `keytool`):
  - `ANDROID_KEYSTORE_PATH`
  - `ANDROID_KEYSTORE_PASS`
  - `ANDROID_KEY_ALIAS`
  - `ANDROID_KEY_PASS`
- **Runtime configuration** (when any is set, writes `tv-godot/assets/config/runtime_config.json`):
  - `PLAYHOUSE_FIREBASE_API_KEY`
  - `PLAYHOUSE_FIREBASE_PROJECT_ID`
  - `PLAYHOUSE_REMOTE_BASE_URL`
- **Custom image tag**: `PLAYHOUSE_GODOT_IMAGE` (defaults to `playhouse-godot-android`)

### Build Stripped Godot 4.4.1 Export Templates (Optional Size Optimization)

Compiles minimal `template_release` Web & Android export templates (`optimize=size lto=full`, `text_server_fb`, unused physics/XR/importer/codec modules stripped) into `docker/godot-android/.stripped-templates/` (gitignored):

```bash
./docker/godot-android/build-templates.sh --target all
```

By default, `build-web.sh` and `build-apk.sh` use the full standard Godot 4.4.1 export templates. Set `PLAYHOUSE_USE_STRIPPED_TEMPLATES=1` to mount and use the stripped templates. In GitHub Actions, run the **Build Stripped Godot 4.4.1 Templates** workflow (`build-godot-templates.yml`) to publish them to the `godot-templates-4.4.1` release tag for `deploy.yml` and `build-tv-apk.yml`.
