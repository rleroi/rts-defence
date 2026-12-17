#!/bin/bash
# Installs the newest Bulwark build for macOS (Apple silicon) and starts it.
#
#   curl -fsSL https://raw.githubusercontent.com/rleroi/rts-defence/main/install-macos.sh | bash
#
# The builds are not notarized by Apple, so a copy downloaded with a browser is
# blocked by Gatekeeper. A copy fetched with curl carries no quarantine mark and
# simply opens. Set BULWARK_DIR to install somewhere other than ~/Applications,
# BULWARK_NO_OPEN=1 to install without starting the game.
set -euo pipefail

REPO="rleroi/rts-defence"
TARGET="${BULWARK_DIR:-$HOME/Applications}"

if [ "$(uname -s)" != "Darwin" ] || [ "$(uname -m)" != "arm64" ]; then
	echo "This installer is for Macs with Apple silicon." >&2
	exit 1
fi

# Newest release first; pre-releases count.
url=$(curl -fsSL "https://api.github.com/repos/$REPO/releases?per_page=5" \
	| grep -o '"browser_download_url": *"[^"]*macos-arm64\.zip"' | head -1 | sed 's/.*"\(https[^"]*\)"/\1/')
if [ -z "$url" ]; then
	echo "No macOS build found on https://github.com/$REPO/releases" >&2
	exit 1
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
echo "Downloading $url"
curl -fL --progress-bar -o "$work/bulwark.zip" "$url"
unzip -q "$work/bulwark.zip" -d "$work"
if [ ! -d "$work/Bulwark.app" ]; then
	echo "The download did not contain Bulwark.app" >&2
	exit 1
fi

mkdir -p "$TARGET"
rm -rf "$TARGET/Bulwark.app"
mv "$work/Bulwark.app" "$TARGET/Bulwark.app"
# In case the download was marked after all.
xattr -dr com.apple.quarantine "$TARGET/Bulwark.app" 2>/dev/null || true
echo "Installed $TARGET/Bulwark.app"
if [ -z "${BULWARK_NO_OPEN:-}" ]; then
	open "$TARGET/Bulwark.app"
fi
