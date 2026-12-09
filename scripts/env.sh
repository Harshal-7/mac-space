# Shared setup for the build and test scripts (sourced, not run).
# With only the Command Line Tools (no Xcode), the newest macOS SDK expects SwiftUI's macro
# plugin, which the tools don't ship. In that case build against the newest SDK that doesn't need it.
DEV_DIR="$(xcode-select -p)"
if [ -z "${SDKROOT:-}" ] && [ -z "$(find "$DEV_DIR" -name 'libSwiftUIMacros*' -print -quit 2>/dev/null)" ]; then
  for sdk in $(ls -d "$DEV_DIR"/SDKs/MacOSX26*.sdk 2>/dev/null | sort -V -r); do
    export SDKROOT="$sdk"
    break
  done
fi
