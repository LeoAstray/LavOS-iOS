#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
device=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = [(d["name"] == "iPhone 16 Pro", runtime, d["udid"])
           for runtime, entries in json.load(sys.stdin)["devices"].items()
           if "iOS-26-" in runtime
           for d in entries if d["name"].startswith("iPhone")]
print(max(devices)[2])')
xcrun simctl list devices | grep -F "$device"
xcrun simctl boot "$device"
app="$PWD/build/simulator/LavOS.app"
bash scripts/compile.sh iphonesimulator "$(uname -m)" "$PWD/build/simulator"
codesign --force --sign - "$app"
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" "$app"
sleep 3
xcrun simctl io "$device" screenshot build/icono.png

# Evitar falsos positivos del reloj de Inicio y fotogramas de arranque en blanco.
xcrun --sdk macosx swiftc scripts/check_screen.swift -o build/check_screen
for view in inicio browser pointer layouts tiles full pair find; do
    if [[ "$view" == pointer ]]; then
        xcrun simctl launch --console "$device" dev.leoastray.lavos --pointer >build/pointer.log 2>&1 &
        for attempt in {1..125}; do
            if grep -q 'POINTER_' build/pointer.log; then break; fi
            sleep 1
        done
        grep -E '^PRUEBA_(WEB|ENVIO|ZOOM|BUSCAR) ' build/pointer.log || true
        grep -oE 'POINTER_(OK|FAILED)' build/pointer.log || echo "Comprobar imagen del simulador"
    else
        xcrun simctl launch "$device" dev.leoastray.lavos "--$view"
    fi
    for attempt in 1 2 3; do
        sleep 9
        xcrun simctl io "$device" screenshot "build/$view.png"
        if build/check_screen "build/$view.png"; then break; fi
        echo "Revisar captura de $view en el intento $attempt" >&2
    done
    xcrun simctl terminate "$device" dev.leoastray.lavos
done
