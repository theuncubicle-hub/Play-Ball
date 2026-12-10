#!/bin/bash
# Takes App Store screenshots in the iPhone and Apple Watch simulators.
# The app's hidden screenshot mode (Shared/ShotMode.swift) stages each scene.
set -uo pipefail
OUT="$PWD/shots"; mkdir -p "$OUT/iphone" "$OUT/watch"

pick() { # $1 = name pattern; prints the UDID of the newest available simulator that matches
  xcrun simctl list devices available -j | python3 -c '
import json,sys,re
pat=re.compile(sys.argv[1]); best=None
for rt,devs in json.load(sys.stdin)["devices"].items():
    for d in devs:
        if pat.search(d["name"]):
            key=(rt,d["name"])
            if best is None or key>best[0]: best=(key,d["udid"],d["name"])
print(best[1] if best else ""); print(best[2] if best else "", file=sys.stderr)' "$1"
}
PHONE=$(pick 'iPhone.*Pro Max'); WATCH=$(pick 'Apple Watch Ultra')
[ -n "$PHONE" ] && [ -n "$WATCH" ] || { echo "::error::Simulator not found"; xcrun simctl list devices available; exit 1; }
echo "::notice::iPhone $PHONE  Watch $WATCH"

build() { # scheme, udid
  xcodebuild build -project PlayBall.xcodeproj -scheme "$1" -destination "id=$2" -configuration Debug \
    -derivedDataPath "$PWD/dd" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO 2>&1 | tee -a build.log | grep -E "error:|BUILD (SUCCEEDED|FAILED)" || true
}
build PlayBall "$PHONE"
build PlayBallWatch "$WATCH"
grep -q "error:" build.log && { grep "error:" build.log | sort -u | head -20 | sed 's/^/::error::/'; exit 1; }

APP=$(find dd/Build/Products/Debug-iphonesimulator -maxdepth 1 -name "PlayBall.app" | head -1)
WAPP=$(find dd/Build/Products/Debug-watchsimulator -maxdepth 1 -name "PlayBallWatch.app" | head -1)
echo "apps: $APP  $WAPP"

for D in "$PHONE" "$WATCH"; do xcrun simctl boot "$D" 2>/dev/null; xcrun simctl bootstatus "$D" -b >/dev/null; done
xcrun simctl status_bar "$PHONE" override --batteryState charged --batteryLevel 100 --cellularMode active --cellularBars 4 --wifiBars 3 || true
xcrun simctl install "$PHONE" "$APP"
xcrun simctl install "$WATCH" "$WAPP"

shoot() { # device-dir udid bundle name scene park sky first last step
  local dir=$1 dev=$2 bid=$3 name=$4 scene=$5 park=$6 sky=$7 t0=$8 t1=$9 step=${10}
  xcrun simctl terminate "$dev" "$bid" 2>/dev/null
  xcrun simctl launch "$dev" "$bid" -shot "$scene" -shotPark "$park" -shotSky "$sky" >/dev/null
  local t=0
  sleep "$t0"; t=$t0
  while (( $(echo "$t <= $t1" | bc) )); do
    xcrun simctl io "$dev" screenshot --type=png "$OUT/$dir/${name}_$(printf '%05.1f' "$t").png" >/dev/null 2>&1
    sleep "$step"; t=$(echo "$t + $step" | bc)
  done
}
P=com.theuncubicle.playball; W=com.theuncubicle.playball.watchkitapp
# Warm-up launches (the first launch after install does first-run setup)
for D in "$PHONE:$P" "$WATCH:$W"; do xcrun simctl launch "${D%%:*}" "${D##*:}" >/dev/null; sleep 10; xcrun simctl terminate "${D%%:*}" "${D##*:}"; done
# iPhone (home runs land about 6-8 s after launch)
shoot iphone "$PHONE" $P 1_la_hr      hr   la  day   6 13 0.5
shoot iphone "$PHONE" $P 2_nyb_hr     hr   nyb night 6 13 0.5
shoot iphone "$PHONE" $P 3_den_night  game den night 6 12 3
shoot iphone "$PHONE" $P 4_sf_day     game sf  day   6 12 3
shoot iphone "$PHONE" $P 5_atl_hr     hr   atl night 6 13 0.5
# Watch
shoot watch  "$WATCH" $W 1_la_night_hr hr  la  night 6 13 0.5
shoot watch  "$WATCH" $W 2_den_day    game den day   6 12 3
shoot watch  "$WATCH" $W 3_chi_night  game chi night 6 12 3
shoot watch  "$WATCH" $W 4_sf_day_hr  hr   sf  day   6 13 0.5
ls -R "$OUT" | head -200
