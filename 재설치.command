#!/bin/zsh
# 더블 클릭하면 FilmSim을 Release로 빌드해서 연결된 아이폰에 다시 설치하고 실행합니다.
# AltStore/AltServer 없이 Xcode 서명(Apple ID는 Xcode에 로그인된 것)을 씁니다.
# 무료 계정은 7일 뒤 만료되므로, 만료되면 이 파일을 다시 더블 클릭하세요.

cd "$(dirname "$0")" || exit 1

BUNDLE_ID="com.youngjaejung.FilmSim"
APP="build/Build/Products/Release-iphoneos/FilmSim.app"

pause_exit() { echo; echo "$1"; echo "아무 키나 누르면 창이 닫힙니다."; read -k 1; exit "${2:-0}"; }

# 페어링된 아이폰 찾기 (연결 중인 기기를 먼저, 없으면 페어링된 첫 기기)
JSON="$(mktemp -t filmdev).json"
xcrun devicectl list devices --json-output "$JSON" >/dev/null 2>&1
DEVICE="$(/usr/bin/python3 -I - "$JSON" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
best = None
for x in d.get("result", {}).get("devices", []):
    hw = x.get("hardwareProperties", {})
    cp = x.get("connectionProperties", {})
    if hw.get("platform") != "iOS" or cp.get("pairingState") != "paired":
        continue
    if cp.get("tunnelState") == "connected":
        best = x["identifier"]; break
    best = best or x["identifier"]
if best:
    print(best)
PY
)"
rm -f "$JSON"

if [ -z "$DEVICE" ]; then
  pause_exit "연결된 아이폰을 찾지 못했습니다. USB 연결, 잠금 해제, '이 컴퓨터를 신뢰'를 확인하세요." 1
fi
echo "기기: $DEVICE"

echo "== 빌드 (Release) =="
xcodebuild -project FilmSim.xcodeproj -scheme FilmSim -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath build \
  -allowProvisioningUpdates -quiet build \
  || pause_exit "빌드 실패. Xcode에 Apple ID가 로그인되어 있는지 확인하세요." 1

echo "== 설치 =="
xcrun devicectl device install app --device "$DEVICE" "$APP" \
  || pause_exit "설치 실패. 아이폰 잠금을 풀고 개발자 모드가 켜져 있는지 확인하세요." 1

echo "== 실행 =="
xcrun devicectl device process launch --device "$DEVICE" --terminate-existing "$BUNDLE_ID" \
  || echo "(자동 실행 실패: 아이폰에서 직접 여세요. 잠금 상태면 실행되지 않습니다.)"

pause_exit "완료. 앞으로 7일간 사용할 수 있습니다."
