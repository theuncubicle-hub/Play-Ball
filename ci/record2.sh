#!/bin/bash
# TikTok footage: everything at night with the scoreboard clock frozen at 10:00.
set -uo pipefail
OUT="$PWD/rec2"; mkdir -p "$OUT/iphone" "$OUT/watch" "$OUT/parks"
pick() {
  xcrun simctl list devices available -j | python3 -c '
import json,sys,re
pat=re.compile(sys.argv[1]); best=None
for rt,devs in json.load(sys.stdin)["devices"].items():
    for d in devs:
        if pat.search(d["name"]):
            key=(rt,d["name"])
            if best is None or key>best[0]: best=(key,d["udid"],d["name"])
print(best[1] if best else "")' "$1"
}
PHONE=$(pick 'iPhone.*Pro Max'); WATCH=$(pick 'Apple Watch Ultra')
xcodebuild build-for-testing -project PlayBall.xcodeproj -scheme PlayBallDemo -destination "id=$PHONE" -derivedDataPath "$PWD/dd" CODE_SIGNING_ALLOWED=NO 2>&1 | tee build.log | grep -E "error:|TEST BUILD"
grep -q "error:" build.log && { grep "error:" build.log | sort -u | head -20 | sed 's/^/::error::/'; exit 1; }
xcodebuild build -project PlayBall.xcodeproj -scheme PlayBallWatch -destination "id=$WATCH" -derivedDataPath "$PWD/dd" CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E "error:|BUILD (SUCCEEDED|FAILED)"

xcrun simctl boot "$PHONE" 2>/dev/null; xcrun simctl bootstatus "$PHONE" -b >/dev/null
xcrun simctl status_bar "$PHONE" override --time "2026-12-11T10:00:00Z" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
xcrun simctl install "$PHONE" "$(find dd/Build/Products/Debug-iphonesimulator -maxdepth 1 -name PlayBall.app | head -1)"
P=com.theuncubicle.playball; W=com.theuncubicle.playball.watchkitapp
xcrun simctl launch "$PHONE" $P >/dev/null; sleep 8; xcrun simctl terminate "$PHONE" $P

rec() { # dev bundle out seconds scene park
  xcrun simctl terminate "$1" "$2" 2>/dev/null; sleep 1
  xcrun simctl io "$1" recordVideo --codec=h264 --force "$3" & local R=$!; sleep 2
  xcrun simctl launch "$1" "$2" -shot "$5" -shotPark "$6" -shotSky night -shotClock 22:00 >/dev/null
  sleep "$4"; kill -INT $R; wait $R 2>/dev/null
}
rec "$PHONE" $P "$OUT/iphone/game.mp4" 24 game la
rec "$PHONE" $P "$OUT/iphone/hr.mp4" 18 hr la
# tap to swing, driven by the UI test
xcrun simctl terminate "$PHONE" $P 2>/dev/null
xcrun simctl io "$PHONE" recordVideo --codec=h264 --force "$OUT/iphone/tap.mp4" & R=$!; sleep 2
xcodebuild test-without-building -project PlayBall.xcodeproj -scheme PlayBallDemo -destination "id=$PHONE" -derivedDataPath "$PWD/dd" \
  -only-testing:PlayBallUITests/DemoWalkthrough/testTapToSwing -parallel-testing-enabled NO 2>&1 | grep -E "Test Case|error" | head
sleep 1; kill -INT $R; wait $R 2>/dev/null
# all 7 parks at night, 10:00
for park in la sf nyb bos chi atl den; do
  xcrun simctl terminate "$PHONE" $P 2>/dev/null; sleep 1
  xcrun simctl launch "$PHONE" $P -shot game -shotPark $park -shotSky night -shotClock 22:00 >/dev/null; sleep 7
  xcrun simctl io "$PHONE" screenshot --type=png "$OUT/parks/$park.png" >/dev/null 2>&1
done
# watch
xcrun simctl boot "$WATCH" 2>/dev/null; xcrun simctl bootstatus "$WATCH" -b >/dev/null
xcrun simctl status_bar "$WATCH" override --time "2026-12-11T10:00:00Z" 2>&1 | head -2 || true
xcrun simctl install "$WATCH" "$(find dd/Build/Products/Debug-watchsimulator -maxdepth 1 -name PlayBallWatch.app | head -1)"
xcrun simctl launch "$WATCH" $W >/dev/null; sleep 8; xcrun simctl terminate "$WATCH" $W
rec "$WATCH" $W "$OUT/watch/hr.mp4" 20 hr la
rec "$WATCH" $W "$OUT/watch/game.mp4" 26 game la
ls -laR "$OUT"
