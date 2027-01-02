#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_NAME="Plume Mail"
APP_DIR="$DIST_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

INSTALL_ENABLED="${PLUME_INSTALL:-1}"
INSTALL_DIR="${PLUME_INSTALL_DIR:-/Applications}"
AUTO_OPEN="${PLUME_OPEN:-0}"
BUILD_MODE="${PLUME_BUILD_MODE:-release}" # release | fast (debug) | dist (LTO)
SKIP_BUILD="${PLUME_SKIP_BUILD:-0}"

while [ $# -gt 0 ]; do
  case "$1" in
    --no-install)
      INSTALL_ENABLED=0
      shift
      ;;
    --install)
      INSTALL_ENABLED=1
      shift
      ;;
    --install-dir)
      INSTALL_DIR="${2:?--install-dir requires a path}"
      shift 2
      ;;
    --open|--launch)
      AUTO_OPEN=1
      shift
      ;;
    --fast|--debug)
      BUILD_MODE="fast"
      shift
      ;;
    --dist)
      BUILD_MODE="dist"
      shift
      ;;
    --skip-build|--repackage-only)
      SKIP_BUILD=1
      shift
      ;;
    *)
      echo "Unknown option: $1" >&2
      echo "Usage: $0 [--install|--no-install] [--install-dir <path>] [--open] [--fast|--dist] [--skip-build]" >&2
      exit 1
      ;;
  esac
done

TOTAL_STEPS=3
if [ "$INSTALL_ENABLED" = "1" ]; then
  TOTAL_STEPS=4
fi

case "$BUILD_MODE" in
  fast)
    RUST_PROFILE_ARGS=()
    RUST_BIN_PATH="$ROOT_DIR/target/debug/plume"
    SWIFT_CONFIG="debug"
    SWIFT_EXTRA_ARGS=(--product PlumeApp --disable-index-store -debug-info-format none)
    ;;
  dist)
    RUST_PROFILE_ARGS=(--profile dist)
    RUST_BIN_PATH="$ROOT_DIR/target/dist/plume"
    SWIFT_CONFIG="release"
    SWIFT_EXTRA_ARGS=(--product PlumeApp --disable-index-store)
    ;;
  *)
    RUST_PROFILE_ARGS=(--release)
    RUST_BIN_PATH="$ROOT_DIR/target/release/plume"
    SWIFT_CONFIG="release"
    SWIFT_EXTRA_ARGS=(--product PlumeApp --disable-index-store)
    ;;
esac

SWIFT_OUT_DIR="$ROOT_DIR/apple/.build/${SWIFT_CONFIG}"

HALF_JOBS=$(( $(sysctl -n hw.ncpu 2>/dev/null || echo 8) / 2 ))
if [ "$HALF_JOBS" -lt 2 ]; then
  HALF_JOBS=2
fi

if [ "$SKIP_BUILD" = "1" ]; then
  echo "[1/${TOTAL_STEPS}] Skipping build (--skip-build); verifying existing binaries (${BUILD_MODE} / ${SWIFT_CONFIG})..."
  REBUILD_FLAG=""
  if [ "$BUILD_MODE" = "fast" ]; then
    REBUILD_FLAG=" --fast"
  elif [ "$BUILD_MODE" = "dist" ]; then
    REBUILD_FLAG=" --dist"
  fi
  if [ ! -x "$RUST_BIN_PATH" ]; then
    echo "Error: Missing or non-executable Rust daemon binary at ${RUST_BIN_PATH}." >&2
    echo "Run without --skip-build first (e.g. $0${REBUILD_FLAG} --no-install) or build plume with cargo." >&2
    exit 1
  fi
  if [ ! -x "$SWIFT_OUT_DIR/PlumeApp" ]; then
    echo "Error: Missing or non-executable SwiftUI binary at ${SWIFT_OUT_DIR}/PlumeApp." >&2
    echo "Run without --skip-build first (e.g. $0${REBUILD_FLAG} --no-install) or build PlumeApp with swift build." >&2
    exit 1
  fi
else
  echo "[1/${TOTAL_STEPS}] Building Rust plume (${BUILD_MODE}) and SwiftUI PlumeApp (${SWIFT_CONFIG}) in parallel (jobs=${HALF_JOBS}+${HALF_JOBS})..."
  BUILD_LOG_DIR="$(mktemp -d)"
  cleanup_build_logs() {
    rm -rf "$BUILD_LOG_DIR"
  }
  trap cleanup_build_logs EXIT

  RUST_LOG="$BUILD_LOG_DIR/rust.log"
  SWIFT_LOG="$BUILD_LOG_DIR/swift.log"

  CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-$HALF_JOBS}" cargo build ${RUST_PROFILE_ARGS[@]+"${RUST_PROFILE_ARGS[@]}"} --bin plume --manifest-path "$ROOT_DIR/Cargo.toml" >"$RUST_LOG" 2>&1 &
  RUST_PID=$!

  swift build -c "$SWIFT_CONFIG" -j "$HALF_JOBS" ${SWIFT_EXTRA_ARGS[@]+"${SWIFT_EXTRA_ARGS[@]}"} --package-path "$ROOT_DIR/apple" >"$SWIFT_LOG" 2>&1 &
  SWIFT_PID=$!

  RUST_RC=0
  SWIFT_RC=0
  wait "$RUST_PID" || RUST_RC=$?
  wait "$SWIFT_PID" || SWIFT_RC=$?

  if [ "$RUST_RC" -ne 0 ] || [ "$SWIFT_RC" -ne 0 ]; then
    if [ "$RUST_RC" -ne 0 ]; then
      echo "--- Rust build failed (exit ${RUST_RC}) ---" >&2
      cat "$RUST_LOG" >&2
    fi
    if [ "$SWIFT_RC" -ne 0 ]; then
      echo "--- Swift build failed (exit ${SWIFT_RC}) ---" >&2
      cat "$SWIFT_LOG" >&2
    fi
    exit 1
  fi
  cat "$RUST_LOG"
  cat "$SWIFT_LOG"
  rm -rf "$BUILD_LOG_DIR"
  trap - EXIT
fi

echo "[2/${TOTAL_STEPS}] Assembling ${APP_NAME}.app bundle..."
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR/bin"

cp "$SWIFT_OUT_DIR/PlumeApp" "$MACOS_DIR/PlumeApp"
cp "$RUST_BIN_PATH" "$RESOURCES_DIR/bin/plume"
chmod +x "$MACOS_DIR/PlumeApp" "$RESOURCES_DIR/bin/plume"

# Copy localization .lproj directories directly into Contents/Resources so macOS system menus & Bundle.main resolve them natively
for lproj in "$ROOT_DIR"/apple/Sources/PlumeModels/Resources/*.lproj; do
  if [ -d "$lproj" ]; then
    cp -R "$lproj" "$RESOURCES_DIR/"
  fi
done
if [ -d "$SWIFT_OUT_DIR/PlumeApple_PlumeModels.bundle" ]; then
  cp -R "$SWIFT_OUT_DIR/PlumeApple_PlumeModels.bundle" "$RESOURCES_DIR/"
fi

# Generate crisp programmatic macOS AppIcon.icns if not already present
ICON_SRC="$ROOT_DIR/apple/AppIcon.icns"
if [ ! -f "$ICON_SRC" ]; then
  ICONSET_DIR="$(mktemp -d)/Plume.iconset"
  mkdir -p "$ICONSET_DIR"
  python3 - "$ICONSET_DIR" <<'PY'
import sys, os, math, struct, zlib

out_dir = sys.argv[1]

def write_png(path, w, h, rgba):
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        row_start = y * w * 4
        raw.extend(rgba[row_start:row_start + w * 4])
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 6))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)

def render_icon(size):
    buf = bytearray(size * size * 4)
    r_corner = size * 0.22
    pad = size * 0.08
    for y in range(size):
        for x in range(size):
            # Squircle-like rounded rect mask
            dx = max(abs(x - size / 2) - (size / 2 - pad - r_corner), 0)
            dy = max(abs(y - size / 2) - (size / 2 - pad - r_corner), 0)
            dist = math.hypot(dx, dy)
            alpha = max(0.0, min(1.0, (r_corner - dist) * 1.5))
            if alpha <= 0:
                continue
            t = (x * 0.35 + y * 0.65) / size
            # Deep Apple indigo -> cerulean gradient
            r = int((34 + 28 * (1 - t)))
            g = int((86 + 78 * (1 - t)))
            b = int((218 + 34 * (1 - t)))

            # Stylized envelope + feather chevron in white
            nx = (x - size / 2) / (size * 0.32)
            ny = (y - size / 2) / (size * 0.24)
            in_env = abs(nx) < 1.0 and abs(ny) < 1.0
            flap_dist = abs(ny + 0.55 - abs(nx) * 0.85)
            border = (abs(abs(nx) - 1.0) < 0.09 or abs(abs(ny) - 1.0) < 0.11) and abs(nx) <= 1.05 and abs(ny) <= 1.05
            if in_env and (border or (flap_dist < 0.12 and ny < 0.35)):
                r, g, b = 250, 252, 255
            elif in_env:
                r = min(255, r + 26)
                g = min(255, g + 26)
                b = min(255, b + 20)

            idx = (y * size + x) * 4
            buf[idx] = r
            buf[idx + 1] = g
            buf[idx + 2] = b
            buf[idx + 3] = int(alpha * 255)
    return buf

for sz in [16, 32, 64, 128, 256, 512]:
    rgba = render_icon(sz)
    write_png(os.path.join(out_dir, f"icon_{sz}x{sz}.png"), sz, sz, rgba)
    if sz <= 256:
        rgba2 = render_icon(sz * 2)
        write_png(os.path.join(out_dir, f"icon_{sz}x{sz}@2x.png"), sz * 2, sz * 2, rgba2)
PY
  iconutil -c icns "$ICONSET_DIR" -o "$ICON_SRC"
fi
cp "$ICON_SRC" "$RESOURCES_DIR/AppIcon.icns"
if [ -f "$ROOT_DIR/LICENSE" ]; then
  cp "$ROOT_DIR/LICENSE" "$RESOURCES_DIR/LICENSE"
fi

GIT_COMMIT="$(git -C "$ROOT_DIR" rev-parse --short HEAD 2>/dev/null || echo "unknown")"

cat > "$CONTENTS_DIR/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>zh-Hans</string>
    </array>
    <key>CFBundleDisplayName</key>
    <string>Plume Mail</string>
    <key>CFBundleExecutable</key>
    <string>PlumeApp</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.plume.mail</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Plume Mail</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.4</string>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>CFBundleURLName</key>
            <string>com.plume.mail.deeplink</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>plume</string>
            </array>
        </dict>
        <dict>
            <key>CFBundleTypeRole</key>
            <string>Editor</string>
            <key>CFBundleURLName</key>
            <string>com.plume.mail.mailto</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>mailto</string>
            </array>
        </dict>
    </array>
    <key>CFBundleVersion</key>
    <string>5</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2026 Plume Contributors. Licensed under the MIT License.</string>
    <key>NSRemindersFullAccessUsageDescription</key>
    <string>Plume Mail exports action items extracted from your emails to Apple Reminders when you click Export to Reminders.</string>
    <key>NSRemindersUsageDescription</key>
    <string>Plume Mail exports action items extracted from your emails to Apple Reminders when you click Export to Reminders.</string>
    <key>PlumeBuildMode</key>
    <string>${BUILD_MODE}</string>
    <key>PlumeGitCommit</key>
    <string>${GIT_COMMIT}</string>
</dict>
</plist>
PLIST

DEFAULT_LOCAL_CERT="Plume Mail Local Dev"
SIGN_IDENTITY="${PLUME_SIGN_IDENTITY:-}"
if [ -z "$SIGN_IDENTITY" ]; then
  AVAILABLE_IDENTITIES="$(security find-identity -v -p codesigning 2>/dev/null || true)"
  extract_first_identity() {
    printf '%s\n' "$AVAILABLE_IDENTITIES" \
      | { grep -F "\"$1" || true; } \
      | sed -n 's/^[[:space:]]*[0-9]*)[[:space:]]*[0-9A-Fa-f]*[[:space:]]*"\([^"]*\)".*/\1/p' \
      | head -n 1
  }
  SIGN_IDENTITY="$(extract_first_identity "Developer ID Application:")"
  if [ -z "$SIGN_IDENTITY" ]; then
    SIGN_IDENTITY="$(extract_first_identity "Apple Development:")"
  fi
  if [ -z "$SIGN_IDENTITY" ] && printf '%s\n' "$AVAILABLE_IDENTITIES" | grep -qF "\"${DEFAULT_LOCAL_CERT}\""; then
    SIGN_IDENTITY="$DEFAULT_LOCAL_CERT"
  fi
  if [ -z "$SIGN_IDENTITY" ]; then
    SIGN_IDENTITY="-"
  fi
fi

if [ "$SIGN_IDENTITY" = "-" ]; then
  echo "[3/${TOTAL_STEPS}] Ad-hoc signing ${APP_NAME}.app..."
  codesign --force --deep --sign - "$APP_DIR"
else
  echo "[3/${TOTAL_STEPS}] Signing ${APP_NAME}.app with identity: ${SIGN_IDENTITY} (identifier: com.plume.mail)..."
  codesign --force --sign "$SIGN_IDENTITY" --identifier "com.plume.mail.daemon" "$RESOURCES_DIR/bin/plume"
  if [ -d "$RESOURCES_DIR/PlumeApple_PlumeModels.bundle" ]; then
    codesign --force --sign "$SIGN_IDENTITY" "$RESOURCES_DIR/PlumeApple_PlumeModels.bundle"
  fi
  codesign --force --sign "$SIGN_IDENTITY" --identifier "com.plume.mail" "$APP_DIR"
fi

codesign --verify --deep --strict "$APP_DIR"
echo "Built successfully: $APP_DIR"
echo "Bundle metadata: commit=${GIT_COMMIT} mode=${BUILD_MODE}"

if [ "$INSTALL_ENABLED" = "1" ]; then
  INSTALL_DIR="${INSTALL_DIR%/}"
  INSTALL_APP="$INSTALL_DIR/${APP_NAME}.app"
  echo "[4/${TOTAL_STEPS}] Installing ${APP_NAME}.app to ${INSTALL_APP}..."

  if [ ! -d "$INSTALL_DIR" ]; then
    mkdir -p "$INSTALL_DIR"
  fi
  if [ ! -w "$INSTALL_DIR" ]; then
    echo "Error: ${INSTALL_DIR} is not writable. Re-run with --install-dir ~/Applications or check permissions." >&2
    exit 1
  fi

  # Quit an existing running instance (and its bundled daemon) from the target install location before replacing
  if pgrep -f "$INSTALL_APP/Contents/MacOS/PlumeApp" >/dev/null 2>&1; then
    echo "Stopping running ${INSTALL_APP}..."
    pkill -f "$INSTALL_APP/Contents/MacOS/PlumeApp" || true
    for _ in $(seq 1 20); do
      if ! pgrep -f "$INSTALL_APP/Contents/MacOS/PlumeApp" >/dev/null 2>&1; then
        break
      fi
      sleep 0.1
    done
  fi
  if pgrep -f "$INSTALL_APP/Contents/Resources/bin/plume" >/dev/null 2>&1; then
    echo "Stopping bundled daemon from ${INSTALL_APP}..."
    pkill -f "$INSTALL_APP/Contents/Resources/bin/plume" || true
    for _ in $(seq 1 20); do
      if ! pgrep -f "$INSTALL_APP/Contents/Resources/bin/plume" >/dev/null 2>&1; then
        break
      fi
      sleep 0.1
    done
  fi

  STAGING_APP="${INSTALL_APP}.staging.$$"
  trap 'rm -rf "$STAGING_APP"' EXIT
  rm -rf "$STAGING_APP"
  ditto "$APP_DIR" "$STAGING_APP"
  rm -rf "$INSTALL_APP"
  mv "$STAGING_APP" "$INSTALL_APP"
  trap - EXIT

  codesign --verify --deep --strict "$INSTALL_APP"
  LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
  if [ -x "$LSREGISTER" ]; then
    "$LSREGISTER" -u "$APP_DIR" >/dev/null 2>&1 || true
    while IFS= read -r stale_app; do
      if [ -n "$stale_app" ] && [ "$stale_app" != "$INSTALL_APP" ]; then
        "$LSREGISTER" -u "$stale_app" >/dev/null 2>&1 || true
      fi
    done < <(
      "$LSREGISTER" -dump 2>/dev/null \
        | awk '/^path:/{p=$0} /identifier:[[:space:]]+com\.plume\.mail/{print p}' \
        | sed -n 's/^path:[[:space:]]*\(.*\) (0x[0-9a-fA-F]*)$/\1/p' \
        | sort -u
    )
    "$LSREGISTER" -f "$INSTALL_APP" >/dev/null 2>&1 || true
  fi
  if [ "$APP_DIR" != "$INSTALL_APP" ] && [ -d "$APP_DIR" ]; then
    rm -rf "$APP_DIR"
    echo "Removed staging bundle: $APP_DIR"
  fi
  echo "Installed successfully: $INSTALL_APP"

  if [ "$AUTO_OPEN" = "1" ]; then
    open "$INSTALL_APP"
  fi
elif [ "$AUTO_OPEN" = "1" ]; then
  open "$APP_DIR"
fi
