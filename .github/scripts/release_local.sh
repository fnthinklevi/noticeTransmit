#!/bin/bash
# Q4 发版半自动化脚本：固化 base.md §10.2 中已验证的机械化步骤。
#
# 用法：bash .github/scripts/release_local.sh <A.B.C>
#   例：bash .github/scripts/release_local.sh 1.5.64
#   RELEASE_REUSE_BUILD=1 bash .github/scripts/release_local.sh 1.6.13
#     → 仅当生产代码/版本未变且 build/app/outputs/flutter-apk/v<VER>/ 下已有 4 个 APK 时复用，
#       跳过 4 包编译，但仍复核纯净度/版本、回填与全量自检（失败续跑用，见 base.md §10.2）。
#
# 覆盖：版本一致性预检 → 服务端版本统一盖章 → 快速预检 → format/analyze → 4 APK 构建+纯净度验证 → fileSize 回填
#       version.json + 归档同步 → update.md/徽章缺项检查 → CI 等价自检
#       → **模拟器全功能点击 + 备份导入导出往返（阶段 6，硬闸门）** → 汇总报告。
# 不覆盖（人工步骤）：update.md / docs/base/base.md / base_audit.md 文案撰写、官网内容完备性判断、git 操作、部署、
#       真机（实体手机）覆盖升级与真实推送自检。
set -uo pipefail
# 统一 Python 流编码为 UTF-8，避免 Windows 控制台 cp936 下 tools/extract_changelog.py 打印 emoji 抛
# UnicodeEncodeError 被阶段 2.5 误判为更新条目缺失（2026-12-20 1.6.13+224 首次构建实测）。
export PYTHONIOENCODING=utf-8
export PYTHONUTF8=1

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[0;33m'; NC='\033[0m'
VER="${1:-}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
APKDIR="$ROOT/build/app/outputs/flutter-apk"
PASS=0; FAIL=0

ok()   { echo -e "${GREEN}✅ $*${NC}"; PASS=$((PASS+1)); }
fail() { echo -e "${RED}❌ $*${NC}"; FAIL=$((FAIL+1)); }
warn() { echo -e "${YELLOW}⚠️  $*${NC}"; }
hr()   { echo "────────────────────────────────────────────"; }

# >>> E1 闸门（这两段被 .github/scripts/test_release_gates.sh 按标记原样提取执行，勿改标记）
# update.md 条目必须按**标题行的构件号**匹配。只 grep "v$VER" 时，从 +112 重建到 +113
# 而 update.md 没补 +113 条目也照样通过（v1.5.74 实际发生过），故区分三种红法。
check_update_entry() { # $1=VER $2=BUILD；返回 0=通过，非 0=失败（已打印原因）
    local ver="$1" build="$2" esc
    esc=$(printf '%s' "$ver" | sed 's/\./\\./g')
    if grep -qE "^### v${esc}\+${build}([^0-9]|$)" update.md; then return 0
    elif grep -qE "^### v${esc}\+" update.md; then
        fail "update.md 有 v$ver 的其它构件号、但**没有本次的 +$build**（重建后忘补条目，base.md 步骤 8）"
    else
        fail "update.md 完全没有 v$ver 条目（base.md 步骤 8）"
    fi
    return 1
}
# version.json 回填后的自校验：latestVersion/latestBuild 必须等于本次 pubspec 的 VER+BUILD。
# 回填失败/被 daemon 缓存吞掉时，下载端会继续发旧包与旧 sha256，而脚本一路绿到底。
check_version_json_sync() { # $1=VER $2=BUILD
    local ver="$1" build="$2" vj vjb
    vj=$(grep '"latestVersion"' server/data/version.json | head -1 | grep -oP '"\K[0-9.]+(?=")')
    vjb=$(grep '"latestBuild"' server/data/version.json | head -1 | grep -oP ':\s*\K[0-9]+')
    if [ "$vj" = "$ver" ] && [ "$vjb" = "$build" ]; then return 0; fi
    fail "version.json 为 $vj+$vjb ≠ 本次 $ver+$build（回填未生效：客户端会拿到旧包/旧 sha256）"
    return 1
}
# 下载弹窗里那段说明（version.json 的 changelog）必须是**本次版本**的文案。
# 钉"changelog 首行 == update.md 本次条目的标题行"：只要求"与上一版不同"会放过"抄自别的版本"，
# 而正文有意比 update.md 短，所以逐字比标题行是最便宜又不含糊的判据。
# 为什么要有它：v1.5.76 那一趟四包构建、sha256 回填、阶段 0–5 全绿，而 changelog 整段还是
# 1.5.75 的文案 —— 没有任何一处机器检查读得懂"这是哪一版的说明"。
check_release_notes() { # $1=VER $2=BUILD
    local py out
    py="${PY:-}"
    [ -n "$py" ] || py=$(command -v python 2>/dev/null || command -v python3 2>/dev/null)
    if [ -z "$py" ]; then fail "没找到 python ⇒ 发布说明交叉检查没跑（不是通过，是没跑）"; return 1; fi
    out=$(RELEASE_VER="$1" RELEASE_BUILD="$2" PYTHONIOENCODING=utf-8 "$py" - <<'PYEOF'
import json, os, re, sys

ver = os.environ.get("RELEASE_VER", "")
build = os.environ.get("RELEASE_BUILD", "")

try:
    lines = open("update.md", encoding="utf-8").read().splitlines()
except OSError as e:
    print("RED update.md 读不出来：%s" % e); sys.exit(0)
head_pat = re.compile(r"^###\s+v%s\+%s(\D|$)" % (re.escape(ver), re.escape(build)))
at = next((n for n, l in enumerate(lines) if head_pat.match(l.strip())), None)
if at is None:
    print("RED update.md 没有 v%s+%s 条目 ⇒ 无从核对下载弹窗该写哪一版" % (ver, build)); sys.exit(0)
title = next((l.strip() for l in lines[at + 1:] if l.strip()), "")
if not (title.startswith("**") and title.endswith("**") and len(title) > 4):
    print("RED update.md v%s+%s 条目的第一行不是加粗标题 ⇒ 没有可对照的标题行（发布说明的口径就是这个标题行）"
          % (ver, build)); sys.exit(0)
title = title.strip("*").strip()
# T61 更新流双语：本条目还要有**英文**那条加粗标题行（update.md 的双语约定是
# "先完整中文版，分隔线后为逐条对应的英文翻译"）⇒ 取本条目里**第二条**加粗行。
# 为什么必须取"第二条"而不是"第一条以 ASCII 字母开头的"：某些条目的中文标题本身
# 以 ASCII 开头（"1.5.x ..."），按字母挑会挑到中文那一条，于是英文那一半永远核不到。
title_en = ""
for l in lines[at + 1:]:
    s = l.strip()
    if s.startswith("### "): break
    if s.startswith("**") and s.endswith("**") and len(s) > 4:
        cand = s.strip("*").strip()
        if cand != title:
            title_en = cand
            break
if not title_en:
    print("RED update.md v%s+%s 条目没有英文标题行（分隔线后那一条加粗）⇒ 无从核对 changelogEn"
          % (ver, build)); sys.exit(0)

try:
    data = json.load(open("server/data/version.json", encoding="utf-8"))
except (OSError, ValueError) as e:
    print("RED version.json 读不出来：%s" % e); sys.exit(0)
notes = (data.get("changelog") or "").strip()
first = notes.splitlines()[0].strip() if notes else ""
if not first:
    print("RED version.json 没有 changelog（更新弹窗会是空白）"); sys.exit(0)
if first != title:
    print("RED version.json 的 changelog 首行与本次条目不符：实得「%s」，应为 update.md "
          "v%s+%s 的标题行「%s」" % (first, ver, build, title)); sys.exit(0)
# T61：英文那一半同样要核。客户端按"取不到回退中文"处理，所以**缺字段不会让用户看到空白**
# —— 正因如此，只靠"不发会回退"就以为双语已做，是这条闸门存在的理由。
notes_en = (data.get("changelogEn") or "").strip()
first_en = notes_en.splitlines()[0].strip() if notes_en else ""
if not first_en:
    print("RED version.json 没有 changelogEn（英文系统下更新弹窗仍是中文）"); sys.exit(0)
if first_en != title_en:
    print("RED version.json 的 changelogEn 首行与本次条目不符：实得「%s」，应为 update.md "
          "v%s+%s 的英文标题行「%s」" % (first_en, ver, build, title_en)); sys.exit(0)
print("OK")
PYEOF
)
    if [ "$out" = "OK" ]; then return 0; fi
    case "$out" in
        "RED "*) fail "${out#RED }" ;;
        *) fail "发布说明交叉检查没有输出（python 报错？）：${out:-<空>}" ;;
    esac
    return 1
}
# <<< E1 闸门

[ -d "$ROOT/.git" ] || { echo "请在仓库根目录运行"; exit 2; }
cd "$ROOT"
if ! [[ "$VER" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "用法: bash .github/scripts/release_local.sh <A.B.C>  （例: 1.5.64）"; exit 2
fi
BUILD=$(grep -E '^version:' pubspec.yaml | head -1 | cut -d'+' -f2)
VER_FULL="$VER+$BUILD"
hr; echo "🚀 发版流程：v$VER_FULL（build=$BUILD）"; hr

# ── 阶段 0：版本号同步预检（步骤 5/5.1/5.2/5.3 + version.json）──────────────
echo "── 阶段 0：版本号同步预检 ──"
PUBSPEC_V=$(grep -E '^version:' pubspec.yaml | head -1 | awk '{print $2}' | cut -d'+' -f1)
declare -a CHECK_DOCS=(
    "README.md:badge/Version/$VER/"
    "README-en.md:badge/Version/$VER/"
    "lib/update_manager.dart:_fallbackVersion = '$VER'"
    "android/app/src/main/kotlin/com/fnthink/notice/MainActivity.kt:FALLBACK_VERSION = \"$VER\""
)
SYNC_OK=1
if [ "$PUBSPEC_V" != "$VER" ]; then
    fail "pubspec.yaml 版本($PUBSPEC_V) != 目标($VER)。请先完成版本号四处同步（base.md 步骤 5）"; SYNC_OK=0
fi
for entry in "${CHECK_DOCS[@]}"; do
    f="${entry%%:*}"; pat="${entry#*:}"
    if grep -q "$pat" "$f"; then ok "$f 已同步 $VER"; else fail "$f 未同步为 $VER（缺: $pat）"; SYNC_OK=0; fi
done
VJ_V=$(grep '"latestVersion"' server/data/version.json | head -1 | grep -oP '"\K[0-9.]+(?=")')
if [ "$VJ_V" = "$VER" ]; then ok "version.json 已同步 $VER"; else
    warn "version.json 为 $VJ_V ≠ $VER（阶段 3 将自动回填 latestVersion/latestBuild/链接，fileSize 构建后回填）"
fi
check_update_entry "$VER" "$BUILD" || SYNC_OK=0
[ $SYNC_OK -eq 1 ] || { echo -e "${RED}版本号未就绪，先完成 base.md 步骤 5-8 再运行本脚本${NC}"; exit 1; }

# ── 阶段 0.5：服务端版本统一盖章（@version = pubspec 版本，不依赖 git tag）──
hr; echo "── 阶段 0.5：服务端版本统一盖章 ──"
# 版本解析优先级：SERVER_VERSION → --version → 根 pubspec.yaml → 现有清单兜底。
# 每次发版都统一盖章，保证 42 个清单文件的头块 @version、server_file_meta.json、
# server-manifest.json 三处与当前发版版本一致 —— 不再受「新 tag 到步骤 13.1 才打」的时序影响。
if (cd "$ROOT/server" && npm run --silent server:stamp && npm run --silent server:manifest && npm run --silent server:verify); then
    ok "服务端清单文件 @version 统一为 v$VER（stamp + manifest + verify）"
else
    fail "服务端版本统一盖章失败（server:stamp / server:manifest / server:verify）"
    exit 1
fi

# ── 阶段 0.8：发版前置快速预检（1.6.13 起硬性；防长构建后才发现断言/文案问题）──
hr; echo "── 阶段 0.8：发版前置快速预检 ──"
PREFLIGHT_OK=1
if flutter test test/services/whats_new_test.dart test/architecture/whats_new_guard_test.dart test/architecture/doc_consistency_test.dart test/architecture/release_gate_emulator_test.dart > /tmp/rel_preflight_flutter.log 2>&1; then
    ok "快速预检：更新弹窗/文档一致性/发版闸门守卫通过"
else
    fail "快速预检失败：Flutter 关键断言（见 /tmp/rel_preflight_flutter.log）—— 先修再跑，尚未进入构建"
    PREFLIGHT_OK=0
fi
if (cd "$ROOT/server" && npm test -- --runInBand test/fnthink-landing-copy.test.js > /tmp/rel_preflight_server.log 2>&1); then
    ok "快速预检：官网文案 i18n 守卫通过"
else
    fail "快速预检失败：官网文案 i18n（见 /tmp/rel_preflight_server.log）—— 先修再跑，尚未进入构建"
    PREFLIGHT_OK=0
fi
if ! bash -n .github/scripts/release_local.sh || ! bash -n .github/scripts/release_emulator.sh \
        || ! bash -n .github/scripts/release_androidtest.sh || ! bash -n .github/scripts/release_matrix.sh; then
    fail "快速预检失败：发版脚本语法错误"
    PREFLIGHT_OK=0
fi
[ "$PREFLIGHT_OK" -eq 1 ] || { echo -e "${RED}快速预检未通过，未进入构建；按 base.md §10.2 失败分类先修根因${NC}"; exit 1; }

# ── 阶段 1：format + analyze（步骤 2/2.1/3）──────────────────────────────
hr; echo "── 阶段 1：format + analyze ──"
dart format lib/ test/ > /dev/null 2>&1
if dart format --set-exit-if-changed lib/ > /dev/null 2>&1; then ok "dart format 幂等"; else fail "dart format 未收敛"; fi
A=$(flutter analyze 2>&1 | tail -1)
if [[ "$A" == *"No issues found"* ]]; then ok "flutter analyze: $A"; else fail "flutter analyze: $A"; fi
# 幻念推送包（T71，path 依赖）：flutter analyze / flutter test 都不会跨进包里，
# 不显式跑就等于这个包没有门禁。
if (cd packages/fnthink_push && dart analyze --fatal-infos > /dev/null 2>&1); then
    ok "fnthink_push analyze（包内）"
else
    fail "fnthink_push analyze（包内）—— 主 App 的 analyze 看不见这个目录"
fi

# ── 阶段 2：构建 4 个 Release APK（步骤 6，逐构建前停 daemon 防环境残留）──
hr; echo "── 阶段 2：构建 4 个 Release APK ──"
mkdir -p "$APKDIR/v$VER"
# ⚠ 归档名只带版本号（维护者 2026-12-05）：构建号在 APK 的 versionCode 里，不进资产名，
#   也不进任何公开链接。version.json 的 downloads 直接取 build_one 的 $3（文件名），
#   改一处即两处同步 —— 只在一边改，兜底源那条路会在 CDN 挂掉的那天才 404。
build_one() { # $1=flutter target  $2=env 值  $3=归档名
    (cd android && ./gradlew --stop --console=plain > /dev/null 2>&1) || true
    if [ -n "$2" ]; then
        FLUTTER_TARGET_PLATFORM="$2" flutter build apk --release --target-platform "$1" > /tmp/rel_build.log 2>&1
    else
        flutter build apk --release --target-platform "$1" > /tmp/rel_build.log 2>&1
    fi
    local rc=$?
    if [ $rc -ne 0 ]; then fail "$3 构建失败（见 /tmp/rel_build.log）"; return 1; fi
    cp "$APKDIR/app-release.apk" "$APKDIR/v$VER/$3"
    ok "$3 构建完成"
}
if [ "${RELEASE_REUSE_BUILD:-0}" = "1" ]; then
    # 失败续跑用：仅当生产代码/版本未变、且上一轮已产出同一版本的 4 个 APK 时跳过 13 分钟的重复编译；
    # 下面的纯净度/版本验证、回填与阶段 4/5 自检仍照常执行，绝不能把"复用"当成跳过校验。
    REUSE_OK=1
    for f in "notice_arm64_$VER.apk" "notice_arm32_$VER.apk" "notice_x86_$VER.apk" "notice_all_$VER.apk"; do
        if [ -f "$APKDIR/v$VER/$f" ]; then
            ok "复用已有 $f（未重编译）"
        else
            fail "RELEASE_REUSE_BUILD=1 但缺少已有 APK：$APKDIR/v$VER/$f"
            REUSE_OK=0
        fi
    done
    [ "$REUSE_OK" -eq 1 ] || { echo -e "${RED}复用构建条件不满足：先正常构建四包${NC}"; exit 1; }
    warn "RELEASE_REUSE_BUILD=1：复用已有 4 个 APK；仅限生产代码/版本未变，若改了 lib/android/packages/pubspec 必须去掉该变量重新构建"
else
build_one "android-arm64" "android-arm64" "notice_arm64_$VER.apk"  || exit 1
build_one "android-arm"   "android-arm"   "notice_arm32_$VER.apk"  || exit 1
build_one "android-x64"   "android-x64"   "notice_x86_$VER.apk"    || exit 1
unset FLUTTER_TARGET_PLATFORM
build_one "android-arm,android-arm64,android-x64" "" "notice_all_$VER.apk" || exit 1
fi

# 纯净度 + versionName 验证（步骤 6.5；Git Bash 无 zip 格式 tar，用 python zipfile）
PY=""; for c in python python3; do p=$(command -v "$c" 2>/dev/null) || p=""; case "$p" in *WindowsApps*) p="" ;; esac; [ -z "$PY" ] && [ -n "$p" ] && PY="$p"; done
echo "── 步骤 6.5：APK 纯净度 + versionName 验证 ──"
if [ -n "$PY" ]; then
    if "$PY" - "$VER" <<'PYEOF'
import glob, os, sys, zipfile
ver = sys.argv[1]
bad = 0
for apk in sorted(glob.glob(f'build/app/outputs/flutter-apk/v{ver}/*.apk')):
    z = zipfile.ZipFile(apk)
    abis = sorted({n.split('/')[1] for n in z.namelist() if n.startswith('lib/') and n.endswith('.so')})
    name = os.path.basename(apk)
    mf = z.read('AndroidManifest.xml').decode('utf-16-le', errors='ignore')
    if 'all' in name:
        good = set(abis) == {'arm64-v8a', 'armeabi-v7a', 'x86_64'}
    else:
        good = len(abis) == 1
    has_ver = f'v{ver}' in mf or ver in mf
    print(('OK ' if good and has_ver else 'BAD ') + name, abis, f'verName={has_ver}')
    bad += 0 if good and has_ver else 1
sys.exit(1 if bad else 0)
PYEOF
    then ok "纯净度与版本验证通过"; else fail "APK 纯净度/版本验证失败"; fi
else
    fail "未找到 python，跳过纯净度验证（base.md 步骤 6.5 须人工执行）"
fi

# ── 阶段 2.5：从 update.md 自动提取 changelog + changelogEn 写入 version.json ──
hr; echo "── 阶段 2.5：changelog 自动提取（update.md → version.json）──"
# 三个问题的根治：
#   ① 以前手填 version.json 的 changelog — 现在脚本自动从 update.md 对应版本条目提取
#   ② 弹窗用 version.json / Release 用 extract_release_notes.py — 现在两边同一真源（update.md）
#   ③ 三份镜像不一致 — 阶段 3 统一回填 src，这里先把 src = version.json 写对
#
# 为什么在阶段 3 之前：阶段 3 的回填逻辑是 d['changelog'] = src.get('changelog', '')
# 它从 version.json（单一真源）读 changelog 再复制到另两份 —— 所以这一份必须先对。
if [ -f update.md ]; then
    "$PY" tools/extract_changelog.py --version "$VER" --build "$BUILD" --write server/data/version.json
    RC=$?
    if [ $RC -eq 0 ]; then ok "changelog/changelogEn 自动提取（update.md v$VER+$BUILD → version.json）"
    elif [ $RC -eq 1 ]; then fail "update.md 里没找到 v$VER+$BUILD 条目（先补 update.md 再来）"
    elif [ $RC -eq 2 ]; then fail "update.md v$VER+$BUILD 条目格式不对（缺 --- 分隔符或缺中文/英文加粗标题行）"
    elif [ $RC -eq 3 ]; then fail "写 version.json 失败"
    else fail "extract_changelog.py 未知退出码 $RC"
    fi
else
    fail "update.md 不存在 —— 无法提取 changelog"
fi

# ── 阶段 3：fileSize 回填 version.json + 下载链接 + 归档同步（步骤 7/9/10/10.1）──
hr; echo "── 阶段 3：version.json 回填 + 归档同步 ──"
# T170：两站按 UPDATE_REGION 各读 version.cn.json / version.global.json。
# 只回填旧 version.json 会让两站继续报上一版（按站文件优先），所以三份一起写。
"$PY" - "$VER" <<'PYEOF'
import glob, json, os, shutil, hashlib, re, sys
ver = sys.argv[1]
build = int(re.search(r'^version:\s*\S+\+(\d+)', open('pubspec.yaml', encoding='utf-8').read(), re.M).group(1))
mapping = {'notice_arm64': 'arm64', 'notice_arm32': 'arm32', 'notice_x86': 'x86_64', 'notice_all': 'all'}
sizes, names, sha = {}, {}, {}
for apk in sorted(glob.glob(f'build/app/outputs/flutter-apk/v{ver}/*.apk')):
    base = os.path.basename(apk)
    for pre, key in mapping.items():
        if base.startswith(pre):
            sizes[key] = os.path.getsize(apk); names[key] = base
            h = hashlib.sha256()
            with open(apk, 'rb') as f:
                for chunk in iter(lambda: f.read(1 << 20), b''):
                    h.update(chunk)
            sha[key] = h.hexdigest()
src = json.load(open('server/data/version.json', encoding='utf-8-sig'))
targets = [
    ('server/data/version.json', 'https://cdn2.fnthink.top'),
    ('server/data/version.global.json', 'https://cdn2.fnthink.top'),
    ('server/data/version.cn.json', 'https://cdn.fnthink.com'),
]
for path, cdn in targets:
    d = json.load(open(path, encoding='utf-8-sig')) if os.path.exists(path) else dict(src)
    d['latestVersion'], d['latestBuild'] = ver, build
    d['changelog'] = src.get('changelog', '')
    d['changelogEn'] = src.get('changelogEn', '')
    d['downloads'] = {k: f'{cdn}/app/notice/update/{ver}/{names[k]}' for k in names}
    d['fileSizes'] = sizes
    d['sha256'] = sha
    json.dump(d, open(path, 'w', encoding='utf-8'), ensure_ascii=False, indent=2)
    open(path, 'a', encoding='utf-8').write('\n')
os.makedirs(f'server/public/apks/{ver}', exist_ok=True)
for base in names.values():
    shutil.copy2(f'build/app/outputs/flutter-apk/v{ver}/{base}', f'server/public/apks/{ver}/{base}')
print('version 三份回填 + 归档同步完成:', sizes)
PYEOF
if [ $? -eq 0 ]; then ok "version.json / version.global.json / version.cn.json 回填（含 sha256）"; else fail "version 回填失败"; fi
"$PY" - "$VER" <<'PYEOF'
import json, re, sys
ver = sys.argv[1]
build = int(re.search(r'^version:\s*\S+\+(\d+)', open('pubspec.yaml', encoding='utf-8').read(), re.M).group(1))
targets = [
    ('server/data/version.json', 'cdn2.fnthink.top'),
    ('server/data/version.global.json', 'cdn2.fnthink.top'),
    ('server/data/version.cn.json', 'cdn.fnthink.com'),
]
for path, host in targets:
    d = json.load(open(path, encoding='utf-8-sig'))
    assert d['latestVersion'] == ver and d['latestBuild'] == build, f'{path} 版本不对'
    assert len(d.get('sha256', {})) == 4 and len(d.get('fileSizes', {})) == 4, f'{path} 缺 sha/大小'
    assert all(host in u for u in d['downloads'].values()), f'{path} 下载主机不是 {host}'
print('OK')
PYEOF
RC=$?
if [ $RC -eq 0 ]; then ok "三份 version 文件的版本/哈希/下载主机一致"; else fail "三份 version 文件校验失败"; fi
if [ $RC -eq 0 ] && [ "$(ls -1 server/public/apks/$VER/*.apk 2>/dev/null | wc -l)" -eq 4 ]; then
    ok "server/public/apks/$VER 归档同步"
else
    fail "归档同步失败（应有 4 个 APK）"
fi

# ── 阶段 4：缺项显式检查（防漏：update.md/徽章/官网动态化说明）────────────
hr; echo "── 阶段 4：文档缺项检查 ──"
check_update_entry "$VER" "$BUILD" && ok "update.md 条目存在（v$VER_FULL）"
check_version_json_sync "$VER" "$BUILD" && ok "version.json latestVersion/latestBuild == v$VER_FULL"
check_release_notes "$VER" "$BUILD" && ok "下载弹窗说明取自本次条目（version.json changelog 首行 == update.md 标题行）"
grep -q "badge/Version/$VER/" README.md && grep -q "badge/Version/$VER/" README-en.md && ok "README 双语徽章已同步" || fail "README 徽章未同步"
warn "人工确认项：官网 index.html 是否需要内容/文案更新（版本号已动态化，常规发版免更新）；docs/base/base_audit.md 审计条目 / docs/base/base.md 技术栈校准；隐私政策（如涉数据采集变更）"

# ── 阶段 5：CI 等价自检（步骤 9.1）────────────────────────────────────────
hr; echo "── 阶段 5：CI 等价自检 ──"
T=$(flutter test 2>&1 | tail -1)
[[ "$T" == *"All tests passed"* ]] && ok "flutter test: $T" || fail "flutter test: $T"
# T09 证据矩阵的欠账必须出现在交付报告里。守卫每次都会打印"待人工盖章"清单，但全量
# `flutter test` 时那行被几百行输出淹没 ⇒ 单拎出来重打一次。只展示、不判成败：
# 判成败的是守卫本身（盖章数与 ratchet 不符会红），这里防的是"绿了就没人去看缺了什么"。
flutter test test/architecture/channel_evidence_matrix_test.dart 2>&1 \
    | grep -E "T09 待人工盖章" \
    | while IFS= read -r line; do warn "$line"; done
# 只跑 app 模块单测（与 base.md §10.2 步骤 9.1 / analyze.yml 的 `:app:testDebugUnitTest` 一致）；
# 不带模块前缀会把 camera_android_camerax 等插件自带单测一起拉起，其中 Robolectric 用例会在本机挂死。
(cd android && ./gradlew :app:testDebugUnitTest --console=plain > /tmp/rel_ci.log 2>&1)
[ $? -eq 0 ] && ok "gradlew :app:testDebugUnitTest" || fail "gradlew :app:testDebugUnitTest（见 /tmp/rel_ci.log）"
if bash .github/scripts/check_version_consistency.sh > /tmp/rel_consistency.log 2>&1; then
    ok "check_version_consistency.sh（含 l10n 漏翻）"
else
    fail "check_version_consistency.sh（见 /tmp/rel_consistency.log）"
fi
dart format --set-exit-if-changed lib/ > /dev/null 2>&1 && ok "dart format 幂等" || fail "dart format"
A2=$(flutter analyze 2>&1 | tail -1)
[[ "$A2" == *"No issues found"* ]] && ok "flutter analyze" || fail "flutter analyze: $A2"
# 双端契约测试的 Dart 那一半（服务端那一半随 npm test 跑）
if (cd packages/fnthink_push && dart test > /tmp/fnthink_push_test.log 2>&1); then
    ok "fnthink_push 契约测试（$(tail -1 /tmp/fnthink_push_test.log | cut -c1-40)）"
else
    fail "fnthink_push 契约测试（见 /tmp/fnthink_push_test.log）"
fi
if (cd server && npm test > /tmp/rel_server_test.log 2>&1); then
    NT=$(grep "Tests:" /tmp/rel_server_test.log | tail -1)
    if [[ "$NT" == *"passed"* && "$NT" != *"failed"* ]]; then
        ok "npm test: $NT"
    else
        fail "npm test: $NT（见 /tmp/rel_server_test.log）"
    fi
else
    NT=$(grep "Tests:" /tmp/rel_server_test.log | tail -1)
    fail "npm test: ${NT:-无 Tests 汇总}（见 /tmp/rel_server_test.log）"
fi
# 服务端版本清单闸门（analyze.yml 的「Server version manifest」步骤，2026-12-13 接进本地脚本）
# 为什么独立于 npm test：它是唯一会因「改了 server/ 却没跑 stamp / manifest」而红的闸门。
# 生成动作已前移到阶段 0.5（每次发版按 pubspec 版本统一 stamp/manifest）；这里复核并判红。
SV=$(cd server && npm run --silent server:verify 2>&1)
if [ $? -eq 0 ]; then
    ok "server:verify（头块与清单同版本、清单哈希与文件一致）"
else
    warn "$SV"
    fail 'server:verify —— 按 base.md §10.2 步骤 1.1 检查 server:stamp / server:manifest（阶段 0.5 已按 pubspec 版本统一盖章）'
fi

# ── 阶段 6：模拟器全功能点击 + 导入导出往返（步骤 6.7，硬闸门）────────────
hr; echo "── 阶段 6：模拟器全功能点击 + 备份导入导出往返（5 个 AVD）──"
# 阶段 6 前置检查：6.2 的安全守卫会拒绝任何非模拟器在线；若真机中途连上，等到 6.2 才红会浪费整段
# 模拟器全功能闸门时间。开跑前先拦截；真机只允许在 6.6/真机验证时接入，阶段 6 期间必须断开。
ADB_BIN=$(command -v adb 2>/dev/null || true)
if [ -n "$ADB_BIN" ]; then
    NON_EMU=$("$ADB_BIN" devices | awk '$2=="device" && $1 !~ /^emulator-/ {print $1}' | tr '\n' ' ')
    if [ -n "${NON_EMU// /}" ]; then
        echo -e "${RED}❌ 阶段 6 前置检查：检测到在线真机（$NON_EMU）${NC}"
        echo "请先断开真机（USB 拔线 / 关闭无线调试）再跑阶段 6；6.2 安全守卫会拒绝任何非模拟器设备。"
        exit 1
    fi
    ok "阶段 6 前置检查：无真机在线（仅允许 emulator-*）"
else
    warn "阶段 6 前置检查：PATH 中未找到 adb，跳过真机在线检查"
fi
# 为什么不可跳过：1.5.74 上线后"备份导入后打不开 webhook 设置页"是维护者手点撞出来的，
# 而当时前 5 个阶段全绿。单测/构建/一致性自检都覆盖不到"每个页面进去一次、导入导出真做一次"。
# 本地发版固定五版本全跑：API 24（minSdk）/ 31（Android 12 边界）/ 34（CI 基线）/
# 36（Android 16 本地主力）/ 37（targetSdk）；缺任何一台或任一 AVD 失败都不允许发布。
# GATE_ALLOW_FAIL=1 是**显式**的临时放行口子（调试本闸门自身时用）；正式发版不得设置。
RELEASE_AVDS=(api24_pixel6 api31_pixel6 ci_api34_pixel6 flutter_emulator api37_pixel6)
for RELEASE_AVD in "${RELEASE_AVDS[@]}"; do
    echo "── 阶段 6：$RELEASE_AVD ──"
    if GATE_LOG="/tmp/release_emulator_test_${RELEASE_AVD}.log" bash .github/scripts/release_emulator.sh "$RELEASE_AVD"; then
        ok "模拟器全功能闸门通过（$RELEASE_AVD）"
    elif [ "${GATE_ALLOW_FAIL:-0}" = "1" ]; then
        warn "模拟器闸门失败（$RELEASE_AVD），但 GATE_ALLOW_FAIL=1 ⇒ 本项被显式放行（**这不是发布许可**）"
    else
        fail "模拟器全功能闸门失败（$RELEASE_AVD）—— 按 base.md §10.2，任何一步失败都不允许发布"
    fi
done

# ── 阶段 6.2：Android 仪器测试（5 个 AVD，硬闸门）────────────────────────
hr; echo "── 阶段 6.2：Android 仪器测试（5 个 AVD）──"
# connectedDebugAndroidTest 覆盖 7 个 androidTest 类；API 24/31 验 API 33 以下包裹身份等旧分支，
# API 34/36/37 验原生身份与高版本权限/前台服务分支。只允许目标模拟器在线（脚本内部强制检查）。
for RELEASE_AVD in "${RELEASE_AVDS[@]}"; do
    echo "── 阶段 6.2：$RELEASE_AVD ──"
    if bash .github/scripts/release_androidtest.sh "$RELEASE_AVD"; then
        ok "Android 仪器测试通过（$RELEASE_AVD）"
    else
        fail "Android 仪器测试失败（$RELEASE_AVD）—— 任何一台 AVD 的仪器测试红都不允许发布"
    fi
done

# ── 阶段 6.5：四类稳定性场景回归（P1-1，硬闸门，5 个 AVD）───────────────
hr; echo "── 阶段 6.5：四类稳定性场景回归（5 个 AVD）──"
# 长锁屏 / 弱网 / 低内存 / 进程被杀：1.6.3～1.6.7 那一族回归只在特定设备状态下出现。
# 自动化部分跑全部五个 AVD；过夜锁屏、真实弱网、厂商杀后台等人工项见
# docs/release_regression_matrix.md（脚本末尾会把它们重打一遍）。
# 传本版通用包：矩阵验的是**要发出去的那个包**，不是另一份 debug 构建。
for RELEASE_AVD in "${RELEASE_AVDS[@]}"; do
    echo "── 阶段 6.5：$RELEASE_AVD ──"
    if MATRIX_AVD="$RELEASE_AVD" bash .github/scripts/release_matrix.sh "$APKDIR/v$VER/notice_all_$VER.apk"; then
        ok "稳定性回归矩阵通过（$RELEASE_AVD）"
    elif [ "${MATRIX_ALLOW_FAIL:-0}" = "1" ]; then
        warn "稳定性矩阵失败（$RELEASE_AVD），但 MATRIX_ALLOW_FAIL=1 ⇒ 本项被显式放行（**这不是发布许可**）"
    else
        fail "稳定性矩阵失败（$RELEASE_AVD）—— 任何一类场景红都不允许发布（文档：docs/release_regression_matrix.md）"
    fi
done

# ── 汇总 ──────────────────────────────────────────────────────────────────
hr
if [ $FAIL -eq 0 ]; then
    echo -e "${GREEN}🎉 v$VER 发版机械步骤全部通过（$PASS 项）${NC}"
    echo "剩余人工步骤：docs/base/base_audit.md 审计条目/官网完备性确认 → 先 push 本版本全部提交到当前分支 → git tag v$VER 并 push tag → 部署 server/public"
    # 口径（2026-12-06 维护者确认；2026-12-20 R399 补先后顺序）：tag 带 v 前缀，触发 build-apk.yml 的 `v*` 过滤器，
    # 由 GitHub Actions 构建 4 包并创建 Release；本地包只做真机验证与 server/public 归档。
    # 必须先 push 本版本全部提交到远端分支，再打 tag / push tag（或手动 workflow_dispatch）；
    # 禁止只推 tag 而本版本提交代码尚未 push（CI 会检出旧提交或漏改）。
    if git rev-parse -q --verify "refs/tags/v$VER" >/dev/null; then
        ok "tag v$VER 已存在"
    else
        BRANCH="$(git rev-parse --abbrev-ref HEAD)"
        warn "下一步先推送本版本全部提交：git push origin $BRANCH"
        warn "再打 tag 并推送：git tag v$VER && git push origin v$VER"
        warn "  push tag 后 build-apk.yml 自动构建 4 包并创建 GitHub Release。"
    fi
    exit 0
else
    echo -e "${RED}共 $FAIL 项失败、$PASS 项通过。按 base.md §10.2：任何一步失败都不允许发布${NC}"
    exit 1
fi
