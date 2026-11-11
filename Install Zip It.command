#!/bin/zsh
set -eu
cd "${0:A:h}"
if pgrep -x ZipIt >/dev/null 2>&1 || pgrep -x MicBar >/dev/null 2>&1; then
  echo 'Quit Zip It (or the older MicBar) from its right-click menu, then run this installer again.'
  read -r '?Press Return to close. '
  exit 1
fi
if ! xcode-select -p >/dev/null 2>&1; then
  echo 'Install Apple Command Line Tools, then run this installer again.'
  xcode-select --install
  read -r '?Press Return to close. '
  exit 1
fi
mkdir -p "$HOME/Applications"
if ! ./build.sh "$HOME/Applications/Zip It.app"; then
  echo 'The build failed. Read the error above before closing this window.'
  read -r '?Press Return to close. '
  exit 1
fi
open "$HOME/Applications/Zip It.app"
echo 'Zip It is installed and has been asked to open. It starts muted.'
echo 'Allow notifications and approve its login item if macOS asks.'
echo 'If an old MicBar.app remains, move it out of Applications after checking Zip It works.'
read -r '?Press Return to close the installer. '
