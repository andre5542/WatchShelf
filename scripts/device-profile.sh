#!/usr/bin/env bash
# Writes the Connect IQ device profile that monkeyc reads, from one of our
# store/devices/<id>.json files, so the build needs no files from Garmin's
# SDK Manager. Usage: scripts/device-profile.sh store/devices/fr255m.json
set -euo pipefail
src=${1:?usage: $0 store/devices/<id>.json}
id=$(jq -er .id "$src")
dir="$HOME/.Garmin/ConnectIQ/Devices/$id"
mkdir -p "$dir"
jq '{
  deviceId: .id,
  displayName: .name,
  deviceFamily: "\(.screen.shape)-\(.screen.width)x\(.screen.height)",
  resolution: { width: .screen.width, height: .screen.height },
  pixelFormat: .screen.colors,
  bitsPerPixel: .screen.bitsPerPixel,
  orientation: 0,
  launcherIcon: { width: .launcherIconSize, height: .launcherIconSize },
  appTypes: [ { type: "audioContentProvider", memoryLimit: .audioAppMemoryBytes } ],
  worldWidePartNumber: .partNumber,
  partNumbers: [ {
    number: .partNumber,
    connectIQVersion: .connectIQVersion,
    firmwareVersion: .minFirmware,
    languages: [ .languages[] | { code: ., fontSet: "ww" } ]
  } ]
}' "$src" > "$dir/compiler.json"
echo "Wrote the $id device profile."
