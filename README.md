# FILM_IOS

FILM_APP(웹 버전)을 아이폰 앱으로 옮기는 프로젝트입니다. 지금은 1~2단계(데이터 변환, 색 엔진)까지입니다.

## 구성

| 경로 | 설명 |
|---|---|
| `Package.swift` | Swift 패키지 `FilmCore` (iOS 16+, macOS 13+). 나중에 Xcode 앱 프로젝트가 이 패키지를 가져다 씁니다 |
| `Sources/FilmCore/FilmData.swift` | 필름 데이터 읽기: 카메라 앱 필름 238종 + Lightroom 프로필 32종 (`FilmLibrary.load()`) |
| `Sources/FilmCore/CameraLook.swift` | 카메라 앱 필름 계산. 웹 `tables()`/`apply()`와 같은 정수 계산이라 결과가 비트 단위로 같아야 합니다 |
| `Sources/FilmCore/LutLook.swift` | Lightroom 프로필 계산(8비트 표, 감마 1.8, 삼선형 보간, 노이즈 억제). 띠(64줄)마다 모든 코어로 나눠 계산합니다. `FilmEngine.paint()`가 두 방식을 하나로 묶습니다 |
| `Sources/FilmCore/Resources/*.json` | `films.js`, `lr.js`에서 내보낸 데이터(**손으로 고치지 않음**) |
| `Sources/FilmCore/FilmCatalog.swift` | 화면용 목록: 브랜드 순서(웹 `BRAND_ORDER`), 필름/Lightroom 두 묶음, 브랜드 칩 |
| `FilmSim.xcodeproj` | Xcode 앱 프로젝트(`FilmApp/` 소스 + `FilmCore` 로컬 패키지 연결, 손으로 작성) |
| `FilmApp/` | SwiftUI 앱 소스 (`FilmApp`, `ContentView`, `AppModel`, `PixelImage`). 아래 "앱 실행" 참고 |
| `Tests/FilmCoreTests` | 웹 페이지의 계산 결과(`golden.json`, 필름 12종, 100%)와 Swift 결과를 비교하는 시험 |
| `재설치.command` | 더블 클릭하면 Release 빌드 → 연결된 아이폰에 설치 → 실행(AltStore 불필요, 수동 실행) |
| `tools/export-data.js` | `FILM_APP/films.js`, `lr.js` → JSON (`node tools/export-data.js`) |
| `tools/make-golden.js` | `FILM_APP/app.js`의 `paint()`를 node에서 돌려 비교 기준 `golden.json`을 만듭니다 |

## 앱에서 뺀 것 (웹 버전에는 있음)

- 강도 슬라이더: 모든 필름을 100%로 입힙니다. (`strength` 인자 없음)
- Lightroom 패널(슬라이더 10개)과 톤 커브: 옮기지 않습니다.
- 남기는 것: 카메라 앱 필름(필름 시뮬레이션) 238종과 Lightroom 프로필 32종.

저장: 왼쪽 위 `저장` 버튼이 고른 필름 하나를 원본 크기 JPEG(품질 0.92)로 사진 보관함에 넣습니다(웹의 `저장`과 같은 품질, 여러 필름 동시 저장과 폴더 일괄 저장은 없음). 파일 이름은 `FilmSim <브랜드> <필름>.jpg`.

RAW: 사진 보관함에서 연 RAW 사진은 iOS 기본 RAW 디코더(`CIRAWFilter`)로만 현상하며, 기본 설정 그대로입니다
(노이즈 감소 포함). 웹의 `raw.js`(Sony ARW, Panasonic 직접 현상)는 옮기지 않았고, 웹 결과와 맞추지도 않습니다.
iOS가 지원하지 않는 RAW는 열리지 않고 알림이 뜹니다(파일 속 미리보기 JPEG로 대신 여는 동작도 없음).

아직 없는 것: 없음(계획한 6단계까지 코드는 모두 있음). 색 엔진(`FilmCore`)은 Mac에서 확인했고, 앱 화면(`FilmApp/`)은 시뮬레이터에서 실행해 목록 화면까지 확인했습니다.

## 앱 실행 (Mac)

`FilmSim.xcodeproj`가 이미 있습니다(`FilmApp/` 소스 4개 + 이 폴더의 `FilmCore` 로컬 패키지 연결, iOS 16+, 사진 보관함 읽기·저장 권한 문구 포함).

1. `FilmSim.xcodeproj`를 Xcode로 엽니다.
2. 시뮬레이터: 위쪽에서 기기(예: iPhone 16 Pro)를 고르고 ▶ 실행.
3. 실기기: 아래 "실기기 설치" 순서를 따릅니다.

실행(▶)은 공유 스킴(`FilmSim.xcscheme`)이 **Release**로 빌드하게 해 두었습니다. Lightroom 프로필 계산(주변 25화소 평활 + 3차원 표 보간)이 무거워서, 최적화 없는 Debug에서는 긴 변 1800 사진 한 장에 2분 가까이 걸려 "처리중"에서 멈춘 것처럼 보입니다(Mac 릴리스 측정 1.1초, Debug는 그 100배쯤). Release에서는 앱 시작도 8초 안팎입니다(Debug 20~30초, 그동안 흰 화면).
브레이크포인트로 디버깅하려면 Product > Scheme > Edit Scheme > Run > Build Configuration을 Debug로 바꾸세요.

화면: 위쪽 미리보기(손가락으로 누르고 있으면 원본), 그 아래 `Lightroom | 필름` 전환(앱을 열면 Lightroom이 먼저 선택됨), 브랜드 칩, 필름 썸네일 목록(고른 카드를 다시 누르면 선택이 풀려 보정 없는 원본으로 돌아가며, 별도의 "원본" 카드는 없음). 사진은 오른쪽 위 `+` 버튼, 이름 검색은 위로 당기면 나옵니다.
앱을 열면 사진 보관함의 가장 최근 사진이 자동으로 열립니다(처음 한 번 읽기 권한 팝업이 뜨며, 거부하거나 보관함이 비어 있으면 아무것도 열지 않고 넘어갑니다. 그 사이 직접 사진을 열었다면 덮어쓰지 않습니다).
`+` > `사진 보관함에서`는 메뉴 밖의 `.photosPicker`로 띄웁니다. `PhotosPicker`를 `Menu` 안에 넣으면 메뉴가 닫히며 선택 결과를 받지 못해 사진이 안 열렸기 때문입니다.
썸네일은 사진을 열기 전후 모두 색 차트로 그립니다(사진은 위쪽 미리보기에만 적용). 미리보기는 긴 변 1800으로 줄여서 그립니다.

## 실기기 설치

1. 아이폰: 설정 > 개인정보 보호 및 보안 > **개발자 모드**를 켭니다(재시동 필요).
2. Mac: Xcode > Settings > Accounts에 Apple ID를 추가합니다.
3. `FilmSim.xcodeproj`를 열고 TARGETS > FilmSim > Signing & Capabilities에서 `Automatically manage signing`을 켜고 Team을 고릅니다. 선택하면 `project.pbxproj`에 `DEVELOPMENT_TEAM`이 저장됩니다(이 저장소의 값은 `5GD5T34S86`, 다른 계정이면 본인 Team으로 바꾸세요).
4. Bundle Identifier는 기본값 `com.youngjaejung.FilmSim`입니다. 서명 단계에서 이미 쓰는 ID라는 오류가 나면 고유한 값으로 바꿉니다.
5. 아이폰을 USB로 연결하고 "이 컴퓨터를 신뢰"를 누른 뒤, 위쪽 기기 선택에서 아이폰을 고르고 ▶ 실행합니다.
6. 처음 실행하면 "신뢰할 수 없는 개발자"가 뜹니다. 설정 > 일반 > VPN 및 기기 관리 > 내 Apple ID > **신뢰** 후 다시 엽니다.

터미널로 설치하려면(기기 이름은 `xcrun devicectl list devices`로 확인):

```
xcodebuild -project FilmSim.xcodeproj -scheme FilmSim -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath build -allowProvisioningUpdates build
xcrun devicectl device install app --device <기기 ID> build/Build/Products/Release-iphoneos/FilmSim.app
xcrun devicectl device process launch --device <기기 ID> com.youngjaejung.FilmSim
```

- 터미널에서 `-configuration Debug`로 빌드하면 스킴의 Release 설정이 무시되어 Lightroom 적용이 매우 느립니다. 설치용은 Release로 빌드합니다.
- 개발자 모드가 꺼져 있으면 Xcode가 `Device is busy`로 계속 기다립니다(`xcrun devicectl device info details`의 `developerModeStatus`가 `enabled`여야 함).
- 무료 계정으로 설치한 앱은 7일 뒤 만료됩니다. 다시 설치하면 됩니다.
- **재설치 스크립트**: Finder에서 `재설치.command`를 더블 클릭하면 Release 빌드 → 연결된 아이폰에 설치 → 실행까지 합니다(AltStore 불필요, 자동 반복 없이 수동 실행). 처음 한 번 "확인되지 않은 개발자" 경고가 뜨면 우클릭 > 열기로 엽니다. 아이폰은 USB(또는 Wi-Fi 연결)로 연결하고 잠금을 풀어 둡니다.

## .ipa 만들기와 AltServer 설치

`.ipa`는 아카이브한 뒤 export해서 만듭니다. `ExportOptions.plist`는 저장소에 없으니 아무 위치에 아래 내용으로 만듭니다(`teamID`는 본인 Team으로 바꾸세요).

```
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>development</string>
<key>teamID</key><string>5GD5T34S86</string>
<key>signingStyle</key><string>automatic</string>
</dict></plist>
```

```
xcodebuild archive -project FilmSim.xcodeproj -scheme FilmSim -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/FilmSim.xcarchive -allowProvisioningUpdates
xcodebuild -exportArchive -archivePath build/FilmSim.xcarchive -exportPath build/export \
  -exportOptionsPlist ExportOptions.plist -allowProvisioningUpdates
```

결과는 `build/export/FilmSim.ipa`입니다. Development 인증서로 서명되므로 프로비저닝 프로파일에 등록된 기기에만 설치됩니다. App Store/TestFlight용은 Distribution 인증서가 필요합니다.

AltServer로 아이폰에 넣으려면:

1. Mac에서 AltServer를 켜고, 아이폰을 USB로 연결해 "이 컴퓨터를 신뢰"를 누릅니다. 아이폰 개발자 모드도 켜져 있어야 합니다.
2. 메뉴 막대의 AltServer 아이콘 > **Sideload .ipa…** > 아이폰 이름을 고르고 `FilmSim.ipa`를 선택합니다.
3. Apple ID와 비밀번호를 입력하고 Install을 누릅니다(2단계 인증 코드가 오면 입력). 이 입력은 자동화할 수 없습니다.
4. 처음 실행하면 설정 > 일반 > VPN 및 기기 관리에서 개발자 앱을 **신뢰**합니다.
5. 앱을 열면 사진 접근 팝업이 뜹니다. 허용해야 최근 사진이 자동으로 열립니다. 이미 거부했다면 설정 > FilmSim > 사진에서 바꿉니다.

- AltServer는 `.ipa`를 입력한 Apple ID로 다시 서명합니다. 무료 계정은 7일마다 갱신해야 하고 앱은 3개까지 설치할 수 있습니다.
- AltServer는 연결됐다고 앱을 자동으로 설치하지 않습니다. 직접 Sideload를 시켜야 합니다. 자동 갱신은 아이폰에 AltStore가 설치되어 있고 앱이 그 목록에 있을 때만 됩니다.
- 코드를 고칠 때마다 아카이브와 export를 다시 해서 새 `.ipa`를 설치해야 합니다. 예전 `.ipa`를 다시 넣으면 옛 동작 그대로입니다.
- **Install AltStore…**와 **Enable JIT**는 필요 없습니다. FilmSim은 미리 컴파일된 코드만 쓰므로 JIT가 필요 없고, Sideload만 쓰면 AltStore도 필요 없습니다(대신 7일 뒤 직접 다시 설치).
- Apple ID 입력 없이 설치하려면 위 `devicectl` 방법을 쓰거나, 같은 일을 하는 `재설치.command`(더블 클릭)를 씁니다.

### Wi-Fi로 설치하기

처음 한 번은 USB가 필요합니다.

1. USB로 연결하고 Finder에서 아이폰 > 일반 탭의 **Wi-Fi가 연결되어 있을 때 이 iPhone 보기**를 체크하고 적용합니다.
2. 아이폰과 Mac이 같은 Wi-Fi에 있어야 합니다(게스트 네트워크나 AP 격리 공유기는 안 됨). 아이폰 화면은 켜서 잠금을 풀어 둡니다.
3. USB를 뽑고 `xcrun devicectl device info details --device <기기 이름>`에서 `transportType: localNetwork`, `tunnelState: connected`인지 확인합니다.
4. AltServer > **Sideload .ipa…** 목록에 아이폰이 뜨면 USB 없이 설치할 수 있습니다.

## 확인 방법 (Mac)

```
cd FILM_IOS
swift test
```

- 카메라 앱 필름: 웹 100% 결과와 바이트 단위로 같아야 합니다.
- Lightroom 프로필: 웹은 `Math.pow`, Swift는 libm `pow`를 쓰므로 한 단계(1/255)까지 차이를 허용합니다. 시험이 화소별 차이 개수를 출력합니다.
- 웹 쪽 `films.js`/`lr.js`나 `app.js`의 계산이 바뀌면 `export-data.js`와 `make-golden.js`를 다시 돌립니다.

## 데이터 갱신 기록

- 2026-12-11: Lightroom 프로필 32종을 사이트(erlla.github.io/sony-a7m4-custom-firmware) 2026-12-09판으로 갱신했습니다.
  `FILM_WEB`의 `lr.js`를 `node tools/export-data.js ../FILM_WEB`로 다시 내보내고, `node tools/make-golden.js ../FILM_WEB`로 `golden.json`도 다시 만들었습니다.
  프로필 이름·순서·개수는 그대로이고 색 표 32개가 모두 바뀌었습니다. 카메라 앱 필름 238종(`films.json`)은 변경 없습니다.
  같은 날 Mac(Xcode 16.2, Swift 6.0.3)에서 `swift test`를 돌려 3개 시험이 모두 통과했습니다(Lightroom 6종 비교는 차이 0).

## 확인 상태

- `FilmCore` 패키지: Mac(Xcode 16.2)에서 빌드되고 `swift test` 통과 (2026-12-11).
- `FilmApp/`의 SwiftUI 소스 4개: `FilmSim.xcodeproj`로 iOS 18.2 시뮬레이터(iPhone 16 Pro)에서 빌드·실행됩니다. 필름 238종과 Lightroom 32종 썸네일 목록, 두 탭 전환이 뜨는 것까지 확인했습니다 (2026-12-11).
- 사진 열기와 필름(카메라 앱 필름) 적용: 사진 보관함에서 사진을 열고 필름이 입혀지는 것을 확인했습니다(사용자 확인, 2026-12-11).
- Lightroom 적용: Debug 빌드에서는 너무 느려 "처리중"으로 보였고, Release로 바꾼 뒤 정상 적용되는 것을 확인했습니다. 프로필을 고르면 1~2초 안에 적용됩니다(사용자 확인, 2026-12-11).
- 저장: 사진 보관함에 저장되는 것을 확인했습니다(사용자 확인, 2026-12-11).
- 실기기 설치: iPhone 14 Pro에 Release 빌드를 설치해 실행했습니다(2026-12-11).
- 최근 사진 자동 열기: 아이폰(iPhone 14 Pro)에서 앱을 열면 사진 보관함의 가장 최근 사진이 자동으로 열리는 것을 확인했습니다(사용자 확인, 2026-12-15).
- 아직 확인 전: RAW 열기.
- 이 코드는 Windows에서 작성했습니다. 실행 중 문제가 나오면 알려 주세요.

## 필요한 것

- Mac + Xcode 16.2 이상 (`sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`로 활성화)
- 외부 라이브러리는 없습니다. `tools/`의 node 스크립트는 웹 데이터를 다시 내보낼 때만 필요합니다.
- 실기기 실행: 아이폰 개발자 모드 켜기. iOS 버전이 Xcode가 지원하는 범위 안이어야 합니다.
