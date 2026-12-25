#!/bin/bash
# Dynamic MacNotch.app 빌드 + 애드혹 서명 (Apple Developer 인증서 불필요)
# Builds "Dynamic MacNotch.app" and ad-hoc signs it (no Apple Developer certificate needed).
#
# 사용법 / Usage: scripts/build.sh [--dev] [--zip] [--install] [--run]
#   --dev      개발용 명령(scripts/notchctl)·진단 로그 포함 / include dev commands & diagnostics
#   --zip      배포용 zip 생성 / create the release zip in build/
#   --install  /Applications 에 설치 / install into /Applications
#   --run      빌드한(또는 설치한) 앱 실행 / launch the app
set -euo pipefail
cd "$(dirname "$0")/.."

NAME="Dynamic MacNotch"
EXE="DynamicMacNotch"
BUNDLE_ID="com.dynamicmacnotch.app"
MIN_OS="14.0"

DEV=0; ZIP=0; INSTALL=0; RUN=0
for arg in "$@"; do
  case "$arg" in
    --dev) DEV=1 ;;
    --zip) ZIP=1 ;;
    --install) INSTALL=1 ;;
    --run) RUN=1 ;;
    *) echo "unknown option: $arg" >&2; exit 1 ;;
  esac
done

SWIFT_FLAGS=(
  -c release --arch arm64
  # 빌드한 컴퓨터의 경로(/Users/...)가 실행 파일에 남지 않게 한다 / keep local paths out of the binary
  -Xswiftc -file-prefix-map -Xswiftc "$PWD=."
  -Xswiftc -debug-prefix-map -Xswiftc "$PWD=."
  # 채팅 제목 요약(Apple Intelligence, macOS 26+)은 없는 macOS에서도 앱이 뜨게 약하게 연결한다 / weak-link so macOS 14–15 still launch
  -Xlinker -weak_framework -Xlinker FoundationModels
  # 번역(Translation, macOS 15+)도 같은 이유로 / translation needs macOS 15+
  -Xlinker -weak_framework -Xlinker Translation
  -Xlinker -weak_framework -Xlinker _Translation_SwiftUI
)
[ "$DEV" = 1 ] && SWIFT_FLAGS+=(-Xswiftc -DDEV)
scripts/check-settings-ui.sh   # 설정 화면 규칙 / settings screen rules
/usr/bin/python3 -I scripts/gen-settings-index.py   # 설정 검색 색인 / settings search index
swift build "${SWIFT_FLAGS[@]}"
BIN="$(swift build "${SWIFT_FLAGS[@]}" --show-bin-path)"

APP="build/$NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/$EXE" "$APP/Contents/MacOS/$EXE"
strip -x "$APP/Contents/MacOS/$EXE"   # 디버그 심볼 제거 / drop local symbols
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Resources/en.lproj Resources/ko.lproj "$APP/Contents/Resources/"
# MediaRemote 어댑터: Apple 서명 perl에 로드되어 '모든 미디어'의 재생 정보를 읽는다
# MediaRemote adapter: loaded into Apple-signed perl to read now-playing info for any app
clang -dynamiclib -fobjc-arc -O2 -arch arm64 -mmacosx-version-min="$MIN_OS" -framework Foundation \
  -o "$APP/Contents/Resources/libMRAdapter.dylib" Sources/MediaRemoteAdapter/adapter.m
cp Sources/MediaRemoteAdapter/run.pl "$APP/Contents/Resources/mr_run.pl"
# 번역 도우미: 본 앱 실행 파일은 SDK 14로 표시되어 macOS 번역이 동작하지 않으므로, 번역만 지금 SDK로 빌드한 도우미가 맡는다 (macOS 15+)
# Translation helper: the main binary is stamped SDK 14, which makes macOS Translation refuse to run, so a helper built with the current SDK does it
mkdir -p "$APP/Contents/Helpers"
swiftc -O -target arm64-apple-macos15.0 -file-prefix-map "$PWD=." -debug-prefix-map "$PWD=." \
  -o "$APP/Contents/Helpers/dmn-translate" Sources/TranslateHelper/main.swift
strip -x "$APP/Contents/Helpers/dmn-translate"
codesign --force --options runtime --sign - --identifier "$BUNDLE_ID.translate" "$APP/Contents/Helpers/dmn-translate"   # strip 뒤 다시 서명 / re-sign after strip
# 지정 요구사항을 번들 ID로 고정해, 업데이트해도 macOS 권한(TCC)이 유지되게 한다.
# Pin the designated requirement to the bundle ID so permissions survive updates.
# 안에 든 코드(어댑터·번역 도우미)를 먼저 서명하고 번들을 서명한다. --deep는 번역 도우미를 다시 서명해 검증이 깨진다.
# Sign nested code first, then the bundle; --deep re-signs the helper and breaks verification.
codesign --force --sign - "$APP/Contents/Resources/libMRAdapter.dylib"
# 강화된 런타임: 다른 프로그램이 이 앱에 코드를 끼워 넣어 이 앱의 권한을 빌려 쓰지 못하게 한다. 필요한 권한은 entitlements에 적는다.
# Hardened runtime: other programs can't inject code to borrow this app's permissions. What it needs is listed in the entitlements.
ENTITLEMENTS="Resources/DynamicMacNotch.entitlements"
if [ "$DEV" = 1 ]; then
  # 개발 빌드만: 메모리 도구(leaks, heap)로 볼 수 있게 한다 / dev builds only: allow leaks and heap
  cp "$ENTITLEMENTS" build/dev.entitlements
  /usr/libexec/PlistBuddy -c "Add :com.apple.security.get-task-allow bool true" build/dev.entitlements
  ENTITLEMENTS=build/dev.entitlements
fi
codesign --force --options runtime --entitlements "$ENTITLEMENTS" --sign - \
  --requirements "=designated => identifier \"$BUNDLE_ID\"" "$APP"
codesign --verify --deep --strict "$APP"
echo "빌드 완료 / built: $APP"

if [ "$ZIP" = 1 ]; then
  VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
  OUT="build/Dynamic-MacNotch-$VERSION.zip"
  rm -f "$OUT"
  (cd build && ditto -c -k --keepParent "$NAME.app" "$(basename "$OUT")")
  (cd build && shasum -a 256 "$(basename "$OUT")" | tee "$(basename "$OUT").sha256")
  rm -f "$OUT.sig"
  # 서명이 없으면 앱이 이 zip으로 업데이트하지 않는다 / without the signature, installed apps refuse this update
  if [ -n "${DMN_SIGN_KEY:-}" ]; then
    scripts/sign-update.sh sign "$DMN_SIGN_KEY" "$VERSION" "$OUT"
    scripts/sign-update.sh verify "$VERSION" "$OUT"
  else
    echo "주의: DMN_SIGN_KEY가 없어 서명하지 않음 / note: DMN_SIGN_KEY is not set; the zip is not signed" >&2
  fi
fi

# 빌드 폴더의 앱이 설치된 앱 대신 열리지 않게 등록을 지운다 / keep macOS from launching the build copy instead of the installed app
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
"$LSREGISTER" -u "$PWD/$APP" 2>/dev/null || true

if [ "$INSTALL" = 1 ]; then
  pkill -x "$EXE" 2>/dev/null || true
  rm -rf "/Applications/$NAME.app"
  cp -R "$APP" /Applications/
  # 같은 번들 ID의 복사본이 남아 있으면 macOS가 그쪽을 실행할 수 있다 / a leftover copy with the same bundle ID may get launched instead
  rm -rf "$APP"
  APP="/Applications/$NAME.app"
  "$LSREGISTER" -f "$APP" 2>/dev/null || true
  echo "설치 완료 / installed: $APP"
fi

if [ "$RUN" = 1 ]; then
  pkill -x "$EXE" 2>/dev/null || true
  sleep 0.5
  if [ "$INSTALL" = 1 ]; then
    open "$APP"
  else
    open "$APP" --args --dev-run   # 개발 빌드는 이 인자가 없으면 설치된 앱을 대신 연다 / without it a dev build opens the installed app instead
  fi
fi
