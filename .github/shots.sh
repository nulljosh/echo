#!/bin/bash
# Real App Store pictures: builds the app for the simulator, opens it once per line of shots.txt and photographs it.
# shots.sh <folder> <scheme> <bundle id> <shots.txt> <out>   A line is: name|ENV=1 ENV2=x|launch arguments, ~ for a space inside one|seconds to wait
set -uo pipefail
cd "$GITHUB_WORKSPACE/$1"; [ ! -f project.yml ] || xcodegen --quiet
OUT=$5; mkdir -p "$OUT"
xcodebuild build -quiet -scheme "$2" -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath "$RUNNER_TEMP/dd" -skipMacroValidation -skipPackagePluginValidation ARCHS="$(uname -m)" ONLY_ACTIVE_ARCH=NO CODE_SIGN_IDENTITY=- > "$RUNNER_TEMP/sim.log" 2>&1 || { grep -E 'error:' "$RUNNER_TEMP/sim.log" | sort -u | head -20; tail -5 "$RUNNER_TEMP/sim.log"; exit 1; }
APP=$(for a in "$RUNNER_TEMP"/dd/Build/Products/Debug-iphonesimulator/*.app; do [ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$a/Info.plist")" = "$3" ] && echo "$a"; done | head -1); echo "$APP"
for want in "iphone|iPhone 17 Pro Max" "ipad|iPad Pro 13-inch (M5)"; do
  kind=${want%%|*}; id=$(xcrun simctl list devices available | grep -F "${want#*|} (" | tail -1 | grep -oE '[0-9A-F-]{36}')
  [ -n "$id" ] || { echo "no ${want#*|}"; xcrun simctl list devices available; continue; }
  xcrun simctl bootstatus "$id" -b > /dev/null; sleep 20
  xcrun simctl status_bar "$id" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
  xcrun simctl install "$id" "$APP"
  while IFS='|' read -r name envs args wait; do
    [ -n "$name" ] || continue
    xcrun simctl terminate "$id" "$3" 2>/dev/null
    read -ra A <<< "$args"; A=(${A[@]+"${A[@]//\~/ }"})
    env $(for e in $envs; do echo "SIMCTL_CHILD_$e"; done) xcrun simctl launch "$id" "$3" ${A[@]+"${A[@]}"} < /dev/null; sleep "${wait:-12}"
    xcrun simctl io "$id" screenshot --type=png "$OUT/$kind-$name.png" < /dev/null && sips -s format jpeg -s formatOptions 95 "$OUT/$kind-$name.png" --out "$OUT/$kind-$name.jpg" > /dev/null && rm "$OUT/$kind-$name.png"
  done < "$GITHUB_WORKSPACE/$4"
  xcrun simctl shutdown "$id"
done
ls -la "$OUT"
