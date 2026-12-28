#!/bin/bash
# Builds Sill and installs it to /Applications. Any copy it replaces goes to the Trash.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh
T="$HOME/.Trash/sill-$(date +%s)"
mkdir -p "$T"
# Version 1.0 started from a launch agent and lived in ~/Applications.
OLD="$HOME/Library/LaunchAgents/com.tetwy.sill.plist"
if [ -e "$OLD" ]; then
    launchctl bootout "gui/$(id -u)/com.tetwy.sill" 2>/dev/null || true
    mv "$OLD" "$T/"
fi
killall Sill 2>/dev/null || true
[ ! -e "$HOME/Applications/Sill.app" ] || mv "$HOME/Applications/Sill.app" "$T/Sill-1.0.app"
[ ! -e /Applications/Sill.app ] || mv /Applications/Sill.app "$T/"
rmdir "$T" 2>/dev/null || true
cp -R dist/Sill.app /Applications/
# An ad hoc signature changes with every build, so the old Accessibility entry no longer matches.
tccutil reset Accessibility com.tetwy.sill >/dev/null || true
open /Applications/Sill.app
echo "Installed. Allow Sill in System Settings > Privacy & Security > Accessibility."
