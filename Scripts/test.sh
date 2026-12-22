#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p work/cache
for item in StreamDeck/family.lachmish.gimbal.sdPlugin/*; do
    cmp "$item" "work/plugin/${item#StreamDeck/}" || {
        echo "Rebuild the plugin before testing the updated source." >&2
        exit 1
    }
done
swiftc -O -module-cache-path work/cache Sources/Layout.swift Sources/Bridge.swift Tests/main.swift -o work/test
work/test
nodebin=$(find "$HOME/Library/Application Support/com.elgato.StreamDeck/NodeJS" -path '*/24.*/node' -type f 2>/dev/null | sort | tail -1) || true
"${nodebin:-node}" Tests/dial.js
