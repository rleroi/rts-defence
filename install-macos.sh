#!/bin/bash
# Installs the newest Mazekeep build for macOS (Apple silicon) and starts it.
#
#   curl -fsSL https://raw.githubusercontent.com/rleroi/rts-defence/main/install-macos.sh | bash
#
# The builds are not notarized by Apple, so a copy downloaded with a browser is
# blocked by Gatekeeper. A copy fetched with curl carries no quarantine mark and
# simply opens. Set MAZEKEEP_DIR to install somewhere other than ~/Applications,
# MAZEKEEP_NO_OPEN=1 to install without starting the game.
set -euo pipefail

REPO="rleroi/rts-defence"
TARGET="${MAZEKEEP_DIR:-$HOME/Applications}"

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
curl -fL --progress-bar -o "$work/mazekeep.zip" "$url"
unzip -q "$work/mazekeep.zip" -d "$work"
# Mazekeep.app; releases up to Alpha 02 contain Bulwark.app, the old name.
app=$(cd "$work" && ls -d ./*.app 2>/dev/null | head -1)
app="${app#./}"
if [ -z "$app" ]; then
	echo "The download did not contain the game" >&2
	exit 1
fi

mkdir -p "$TARGET"
rm -rf "${TARGET:?}/$app"
mv "$work/$app" "$TARGET/$app"
# In case the download was marked after all.
xattr -dr com.apple.quarantine "$TARGET/$app" 2>/dev/null || true
echo "Installed $TARGET/$app"
if [ "$app" != "Bulwark.app" ] && [ -d "$TARGET/Bulwark.app" ]; then
	echo "The older copy, $TARGET/Bulwark.app, can be deleted. Your progress is kept."
fi
if [ -z "${MAZEKEEP_NO_OPEN:-}" ]; then
	open "$TARGET/$app"
fi
