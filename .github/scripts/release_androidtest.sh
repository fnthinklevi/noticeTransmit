#!/bin/bash
# 阶段 6.2：在指定模拟器上跑 Android 仪器测试（connectedDebugAndroidTest）。
#
# 用法：bash .github/scripts/release_androidtest.sh [AVD 名]
#   AVD 选择：参数 → ANDROID_AVD_NAME → 默认 ci_api34_pixel6；
#   找不到就报错退出，不再回落列表第一个 AVD。
#   正式发版由 release_local.sh 显式传入五台 AVD（API 24/31/34/36/37）逐台执行。
#
# ⚠ 数据安全：connectedDebugAndroidTest 会安装 debug 包与 test 包并卸载被测应用。
#   因此只允许操作 emulator-*；启动前若发现任何非模拟器在线，或存在目标之外的其它在线设备，
#   直接失败退出（避免 AGP 把测试跑到真机/别的模拟器上）。
set -uo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[0;33m'; NC='\033[0m'
ok()   { echo -e "${GREEN}✅ $*${NC}"; }
fail() { echo -e "${RED}❌ $*${NC}"; }
warn() { echo -e "${YELLOW}⚠️  $*${NC}"; }

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 2

AVD="${1:-${ANDROID_AVD_NAME:-ci_api34_pixel6}}"
sdk_from_local_props() {
    [ -f android/local.properties ] || return 0
    local raw
    raw=$(grep -E '^sdk\.dir=' android/local.properties | head -1 | cut -d= -f2-)
    raw=${raw//\\\\//}
    if printf '%s' "$raw" | grep -qE '^[A-Za-z]:/'; then
        printf '/%s/%s' "$(printf '%s' "${raw:0:1}" | tr 'A-Z' 'a-z')" "${raw:3}"
    else
        printf '%s' "$raw"
    fi
}
SDK="$(sdk_from_local_props || true)"
[ -n "$SDK" ] && [ -d "$SDK" ] || SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/AppData/Local/Android/Sdk}}"
EMULATOR="$SDK/emulator/emulator"
ADB="$SDK/platform-tools/adb"
for c in "$EMULATOR" "$EMULATOR.exe"; do [ -x "$c" ] && EMULATOR="$c" && break; done
for c in "$ADB" "$ADB.exe"; do [ -x "$c" ] && ADB="$c" && break; done
[ -x "$EMULATOR" ] || { fail "找不到 emulator（SDK=$SDK；设 ANDROID_SDK_ROOT 后重试）"; exit 1; }
[ -x "$ADB" ] || { fail "找不到 adb（SDK=$SDK）"; exit 1; }

# ── 选 AVD ────────────────────────────────────────────────────────────────
AVD_LIST=$("$EMULATOR" -list-avds 2>/dev/null | tr -d '\r')
[ -n "$AVD_LIST" ] || {
    fail "本机没有可用 AVD。先建一个（示例）：flutter emulators --create --name flutter_emulator"
    exit 1
}
printf '%s\n' "$AVD_LIST" | grep -qx "$AVD" || {
    fail "AVD '$AVD' 不存在。可用：$(printf '%s ' $AVD_LIST)"
    exit 1
}

# ── 启动（未运行时才启动；跑完只关自己起的）───────────────────────────────
STARTED_BY_US=0
avd_of_serial() {
    "$ADB" -s "$1" emu avd name 2>/dev/null | tr -d '\r' | head -1
}
running_serial_for() {
    local serial
    for serial in $("$ADB" devices | awk '/^emulator-[0-9]+[[:space:]]+device$/ {print $1}'); do
        [ "$(avd_of_serial "$serial")" = "$1" ] && { printf '%s' "$serial"; return 0; }
    done
    return 1
}
cleanup_emulator() {
    local target="${SERIAL:-}"
    if [ -z "$target" ] && [ "$STARTED_BY_US" = "1" ]; then
        target=$(running_serial_for "$AVD" || true)
    fi
    case "$target" in
        emulator-*) : ;;
        *) return 0 ;;
    esac
    if [ "$STARTED_BY_US" = "1" ]; then
        "$ADB" -s "$target" emu kill > /dev/null 2>&1 || true
        ok "已关闭本脚本启动的模拟器 $AVD（$target）"
    fi
}
trap cleanup_emulator EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

SERIAL=$(running_serial_for "$AVD" || true)
if [ -z "$SERIAL" ]; then
    echo "启动模拟器 $AVD（headless，无音频、无启动动画；GPU=${ANDROIDTEST_GPU:-host}）"
    ( "$EMULATOR" -avd "$AVD" -no-window -no-audio -no-boot-anim \
        -gpu "${ANDROIDTEST_GPU:-host}" -no-snapshot-save \
        > "/tmp/release_androidtest_emulator_${AVD}.log" 2>&1 & )
    STARTED_BY_US=1
    for _ in $(seq 1 90); do
        SERIAL=$(running_serial_for "$AVD" || true)
        [ -n "$SERIAL" ] && break
        sleep 2
    done
    [ -n "$SERIAL" ] || {
        fail "180s 内 $AVD 没出现在 adb devices（见 /tmp/release_androidtest_emulator_${AVD}.log）"
        exit 1
    }
else
    warn "复用已在运行的模拟器 $AVD（$SERIAL）：本轮会覆盖安装被测应用"
fi
case "$SERIAL" in
    emulator-*) : ;;
    *) fail "目标设备不是模拟器（$SERIAL）—— 本闸门禁止在真机上跑"; exit 1 ;;
esac
export ANDROID_SERIAL="$SERIAL"

# connectedDebugAndroidTest 会装到 AGP 发现的所有在线设备上：必须只保留目标模拟器。
NON_EMULATOR=$("$ADB" devices | awk '$2 == "device" && $1 !~ /^emulator-/ {print $1}')
if [ -n "$NON_EMULATOR" ]; then
    fail "检测到非模拟器设备在线：$(printf '%s ' $NON_EMULATOR)—— 禁止执行 connectedDebugAndroidTest，请先断开真机"
    exit 1
fi
OTHER_ONLINE=$("$ADB" devices | awk -v self="$SERIAL" '$2 == "device" && $1 != self {print $1}')
if [ -n "$OTHER_ONLINE" ]; then
    fail "检测到目标之外的在线设备：$(printf '%s ' $OTHER_ONLINE)—— 请先关闭其它模拟器，只保留 $AVD"
    exit 1
fi

# ── 等 boot_completed ─────────────────────────────────────────────────────
BOOT=""
for _ in $(seq 1 90); do
    BOOT=$("$ADB" -s "$SERIAL" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
    [ "$BOOT" = "1" ] && break
    sleep 2
done
[ "$BOOT" = "1" ] || { fail "180s 内 sys.boot_completed 仍不为 1"; exit 1; }
ok "模拟器已就绪（$SERIAL，AVD=$AVD）"

# 单阶段补跑时，6.5 稳定性矩阵可能已在同一台 AVD 上装了 release 签名的融合包；
# connectedDebugAndroidTest 要装 debug 包，签名不同会 INSTALL_FAILED_UPDATE_INCOMPATIBLE。
# 这里只操作模拟器，先卸载残留被测包，保证 debug/test 包能干净装上。
"$ADB" -s "$SERIAL" uninstall com.fnthink.notice > /dev/null 2>&1 || true

# ── 跑 Android 仪器测试（7 个 androidTest 类）───────────────────────────
ANDROIDTEST_TIMEOUT=${ANDROIDTEST_TIMEOUT:-1200}
LOG="/tmp/release_androidtest_${AVD}.log"
: > "$LOG"
echo "──── connectedDebugAndroidTest：$AVD（$SERIAL）" >> "$LOG"
(cd "$ROOT/android" && timeout "$ANDROIDTEST_TIMEOUT" bash ./gradlew \
    :app:connectedDebugAndroidTest --console=plain) < /dev/null >> "$LOG" 2>&1
RC=$?
# AGP 9.4 的 connectedDebugAndroidTest 在 instrument runner 安装失败时可能仍打印 BUILD SUCCESSFUL
# （实测 INSTALL_FAILED_UPDATE_INCOMPATIBLE 时 `Failed to install APK` / `AndroidTestRunner failed`
# 却在末尾返回 rc=0），不能只信退出码；命中 runner 失败一律判红，避免假绿。
if [ "$RC" -eq 0 ] && grep -qE "AndroidTestRunner failed|Failed to install APK|Failed to uninstall package" "$LOG"; then
    echo "──── 检测到 AndroidTestRunner 失败但 Gradle 误报成功 ⇒ 判红" >> "$LOG"
    RC=1
fi
echo "──── 结束：rc=$RC" >> "$LOG"
tail -30 "$LOG"
if [ "$RC" -eq 0 ]; then
    ok "Android 仪器测试通过（$AVD）"
else
    if [ "$RC" -eq 124 ]; then
        fail "Android 仪器测试超时（${ANDROIDTEST_TIMEOUT}s，$AVD）—— 完整日志：$LOG"
    else
        fail "Android 仪器测试失败（$AVD）—— 完整日志：$LOG"
    fi
fi
exit "$RC"