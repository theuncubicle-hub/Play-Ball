#!/bin/bash
# Screen recording for App Review: the iPhone app driven by a UI test, then the Apple Watch app.
set -uo pipefail
OUT="$PWD/rec"; mkdir -p "$OUT"
pick() {
  xcrun simctl list devices available -j | python3 -c '
import json,sys,re
pat=re.compile(sys.argv[1]); best=None
for rt,devs in json.load(sys.stdin)["devices"].items():
    for d in devs:
        if pat.search(d["name"]):
            key=(rt,d["name"])
            if best is None or key>best[0]: best=(key,d["udid"],d["name"])
print(best[1] if best else ""); print(best[2] if best else "", best[0][0] if best else "", file=sys.stderr)' "$1"
}
PHONE=$(pick 'iPhone.*Pro Max'); WATCH=$(pick 'Apple Watch Ultra')
echo "::notice::iPhone $PHONE  Watch $WATCH"

xcodebuild build-for-testing -project PlayBall.xcodeproj -scheme PlayBallDemo -destination "id=$PHONE" \
  -derivedDataPath "$PWD/dd" CODE_SIGNING_ALLOWED=NO 2>&1 | tee build.log | grep -E "error:|TEST BUILD|BUILD (SUCCEEDED|FAILED)"
grep -q "error:" build.log && { grep "error:" build.log | sort -u | head -20 | sed 's/^/::error::/'; exit 1; }
xcodebuild build -project PlayBall.xcodeproj -scheme PlayBallWatch -destination "id=$WATCH" -derivedDataPath "$PWD/dd" \
  CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E "error:|BUILD (SUCCEEDED|FAILED)"

xcrun simctl boot "$PHONE" 2>/dev/null; xcrun simctl bootstatus "$PHONE" -b >/dev/null
xcrun simctl status_bar "$PHONE" override --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
xcrun simctl ui "$PHONE" appearance dark || true
APP=$(find dd/Build/Products/Debug-iphonesimulator -maxdepth 1 -name "PlayBall.app" | head -1)
xcrun simctl install "$PHONE" "$APP"
# warm up once (first-run setup), then go back to the home screen
xcrun simctl launch "$PHONE" com.theuncubicle.playball >/dev/null; sleep 8; xcrun simctl terminate "$PHONE" com.theuncubicle.playball
sleep 2

xcrun simctl io "$PHONE" recordVideo --codec=h264 --force "$OUT/iphone.mp4" &
REC=$!; sleep 3
xcodebuild test-without-building -project PlayBall.xcodeproj -scheme PlayBallDemo -destination "id=$PHONE" \
  -derivedDataPath "$PWD/dd" -parallel-testing-enabled NO 2>&1 | tee test.log | grep -E "tapped|fallback|NOT FOUND|Test Case|error" | head -60
sleep 2; kill -INT $REC; wait $REC 2>/dev/null

# Apple Watch: launch, play, home run
xcrun simctl boot "$WATCH" 2>/dev/null; xcrun simctl bootstatus "$WATCH" -b >/dev/null
WAPP=$(find dd/Build/Products/Debug-watchsimulator -maxdepth 1 -name "PlayBallWatch.app" | head -1)
xcrun simctl install "$WATCH" "$WAPP"
xcrun simctl launch "$WATCH" com.theuncubicle.playball.watchkitapp >/dev/null; sleep 8; xcrun simctl terminate "$WATCH" com.theuncubicle.playball.watchkitapp; sleep 2
xcrun simctl io "$WATCH" recordVideo --codec=h264 --force "$OUT/watch.mp4" &
REC=$!; sleep 2
xcrun simctl launch "$WATCH" com.theuncubicle.playball.watchkitapp -shot hr -shotPark la -shotSky night >/dev/null
sleep 24
kill -INT $REC; wait $REC 2>/dev/null
ls -la "$OUT"
