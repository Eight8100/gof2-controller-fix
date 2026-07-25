#!/bin/bash
#
# install.sh — Galaxy on Fire 2 Full HD macOS controller crash fix
#
# Builds the injection shim and creates a launcher app. The game bundle is
# never modified, so its signature and App Store receipt validation are
# untouched.
#
# Usage:  ./install.sh [path to Galaxy on Fire 2 Full HD.app]

set -euo pipefail

APP="${1:-/Applications/Galaxy on Fire 2 Full HD.app}"
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/src/gof2fix.m"
SHIMDIR="$HOME/.gof2fix"
DYLIB="$SHIMDIR/gof2fix.dylib"
LAUNCHER="$HOME/Applications/Galaxy on Fire 2 (Controller Fix).app"

# --------------------------------------------------------------------------
# Checks
# --------------------------------------------------------------------------
if [[ ! -d "$APP" ]]; then
    echo "!! Game not found at:"
    echo "   $APP"
    echo "   Pass the correct path as an argument."
    exit 1
fi

GAME_BIN="$APP/Contents/MacOS/$(defaults read "$APP/Contents/Info" CFBundleExecutable)"
[[ -x "$GAME_BIN" ]] || { echo "!! No executable at $GAME_BIN"; exit 1; }

command -v clang >/dev/null || { echo "!! clang not found. Run: xcode-select --install"; exit 1; }
[[ -f "$SRC" ]] || { echo "!! Source not found at $SRC"; exit 1; }

# Sanity check: the game really does bundle DDHidLib
if ! otool -L "$GAME_BIN" | grep -qi ddhid; then
    echo "!! This build does not link DDHidLib -- the fix does not apply."
    exit 1
fi

# --------------------------------------------------------------------------
# Build
# --------------------------------------------------------------------------
# -arch x86_64 is deliberate: the game is an x86_64 binary and runs under
# Rosetta on Apple Silicon, so the injected library must match the translated
# process, not the host CPU.
echo "==> Building shim"
mkdir -p "$SHIMDIR"
clang -dynamiclib \
    -arch x86_64 \
    -fno-objc-arc \
    -mmacosx-version-min=10.13 \
    -framework Foundation \
    -o "$DYLIB" \
    "$SRC"

codesign -f -s - "$DYLIB"
echo "    $DYLIB"

# --------------------------------------------------------------------------
# Launcher app
# --------------------------------------------------------------------------
echo "==> Creating launcher"
rm -rf "$LAUNCHER"
mkdir -p "$LAUNCHER/Contents/MacOS" "$LAUNCHER/Contents/Resources"

ICON_NAME="$(defaults read "$APP/Contents/Info" CFBundleIconFile 2>/dev/null || echo "")"
ICON_SRC=""
if [[ -n "$ICON_NAME" ]]; then
    [[ "$ICON_NAME" != *.icns ]] && ICON_NAME="$ICON_NAME.icns"
    [[ -f "$APP/Contents/Resources/$ICON_NAME" ]] && ICON_SRC="$APP/Contents/Resources/$ICON_NAME"
fi
[[ -z "$ICON_SRC" ]] && ICON_SRC="$(find "$APP/Contents/Resources" -maxdepth 1 -name '*.icns' | head -1 || true)"
[[ -n "$ICON_SRC" ]] && cp "$ICON_SRC" "$LAUNCHER/Contents/Resources/app.icns"

cat > "$LAUNCHER/Contents/Info.plist" <<PLISTEOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>             <string>Galaxy on Fire 2 (Controller Fix)</string>
    <key>CFBundleIdentifier</key>       <string>local.gof2.controllerfix</string>
    <key>CFBundleExecutable</key>       <string>launch</string>
    <key>CFBundlePackageType</key>      <string>APPL</string>
    <key>CFBundleVersion</key>          <string>1.0</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleIconFile</key>         <string>app.icns</string>
    <key>NSHighResolutionCapable</key>  <true/>
</dict>
</plist>
PLISTEOF

cat > "$LAUNCHER/Contents/MacOS/launch" <<LAUNCHEOF
#!/bin/bash
GAME_BIN="$GAME_BIN"
DYLIB="$DYLIB"

if [[ ! -f "\$DYLIB" ]]; then
    osascript -e 'display alert "Controller fix missing" message "The shim at ~/.gof2fix/gof2fix.dylib is gone. Re-run install.sh to rebuild it." as critical'
    exit 1
fi

if [[ ! -x "\$GAME_BIN" ]]; then
    osascript -e 'display alert "Game not found" message "Galaxy on Fire 2 Full HD is not where the launcher expects it. Re-run install.sh." as critical'
    exit 1
fi

export DYLD_INSERT_LIBRARIES="\$DYLIB"
exec "\$GAME_BIN"
LAUNCHEOF

chmod +x "$LAUNCHER/Contents/MacOS/launch"
touch "$LAUNCHER"

cat <<EOF

==> Done.

    $LAUNCHER

    Double-click it, or drag it to the Dock, and use it instead of the original.
    The original still crashes with a controller attached -- nothing about it
    was modified.

    To uninstall:  rm -rf "$LAUNCHER" "$SHIMDIR"
EOF
