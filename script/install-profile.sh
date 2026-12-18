#!/usr/bin/env bash
# Run after ./script/build.sh --platform apk --skip-pub.
# For ARM64 devices supporting ART 015 and the install-time compiler filter.
set -euo pipefail
cd "$(dirname "$0")/.."

sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
adb="$sdk/platform-tools/adb"
profgen="$sdk/cmdline-tools/latest/bin/profgen"
if [[ -z "${JAVA_HOME:-}" && -d /Library/Java/JavaVirtualMachines/jdk-17.0.2.jdk/Contents/Home ]]; then
  export JAVA_HOME=/Library/Java/JavaVirtualMachines/jdk-17.0.2.jdk/Contents/Home
fi

apk=build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
rules=build/app/intermediates/merged_art_profile/release/baseline-prof.txt
mapping=build/app/outputs/mapping/release/mapping.txt
source_profile=android/app/src/main/baseline-prof.txt
if [[ ! -s "$apk" || ! -s "$rules" || ! -s "$mapping" || "$source_profile" -nt "$rules" ]]; then
  echo "请先用 script/build.sh 构建最新的 ARM64 Release APK。" >&2
  exit 1
fi

api=$("$adb" shell getprop ro.build.version.sdk | tr -d '\r')
if [[ ! "$api" =~ ^[0-9]+$ ]] || (( api < 31 )) ||
   ! "$adb" shell pm help | grep -F -- '--dexopt-compiler-filter' >/dev/null; then
  echo "此设备不支持本脚本的安装时预编译，请使用常规 APK 安装。" >&2
  exit 1
fi

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
unzip -p "$apk" assets/dexopt/baseline.prof > "$tmp/embedded.prof"
"$profgen" dumpProfile -p "$tmp/embedded.prof" -a "$apk" -m "$mapping" -o "$tmp/embedded.txt"
if ! grep -Fq 'Lcom/guozhigq/pilipala/PiliPalaApplication;->onCreate()V' "$tmp/embedded.txt"; then
  echo "APK 中缺少应用启动规则，请检查 Release 构建和 R8 映射。" >&2
  exit 1
fi

# Generate from the actual DEX: converting the legacy embedded profile alone
# can leave type counts at zero, which ART rejects on Android 16.
dm="$tmp/$(basename "$apk" .apk).dm"
"$profgen" bin "$rules" -a "$apk" -m "$mapping" -pf v0_1_5_s -o "$tmp/primary.prof"
zip -q -j -0 "$dm" "$tmp/primary.prof"
"$adb" install-multiple -r --dexopt-compiler-filter speed-profile "$apk" "$dm"
status=$("$adb" shell pm art dump com.guozhigq.pilipala)
if ! grep -Fq 'arm64: [status=speed-profile] [reason=install-dm]' <<<"$status"; then
  echo "APK 已安装，但未确认 ART 按本次配置编译。" >&2
  exit 1
fi
echo "已安装并确认 ARM64 speed-profile / install-dm。"
