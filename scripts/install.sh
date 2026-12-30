#!/bin/bash
# Builds Wysepka from source, puts it into /Applications and starts it.
set -euo pipefail
cd "$(dirname "$0")/.."

if ! xcode-select -p >/dev/null 2>&1; then
  echo "Najpierw zainstaluj narzędzia Apple: xcode-select --install"
  echo "Install Apple's tools first: xcode-select --install"
  exit 1
fi

scripts/build-app.sh
osascript -e 'quit app id "io.github.piotrekpi.Wysepka"' >/dev/null 2>&1 || true
rm -rf /Applications/Wysepka.app
cp -R build/Wysepka.app /Applications/
open /Applications/Wysepka.app
echo "Wysepka działa / is running: /Applications/Wysepka.app"
