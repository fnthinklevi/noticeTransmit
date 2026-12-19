#!/bin/bash
# 检查项目中所有版本号常量是否一致
# 在 CI 中运行，不一致则失败阻止合入
#
# 开发期构建号每构建一次 +1，会领先站点清单（清单记录的是已上架包）；
# CI analyze 显式传 --allow-build-ahead 放行「pubspec build > 清单 build」，
# 发版闸门 release_local.sh 不带此参数，四处版本/构建号仍必须完全一致。

set -euo pipefail

ALLOW_BUILD_AHEAD=0
if [ "${1:-}" = "--allow-build-ahead" ]; then
    ALLOW_BUILD_AHEAD=1
fi

RED='\033[0;31m'
GREEN='\033[0;32m'
NC='\033[0m'

errors=0

# 提取 pubspec.yaml 中的版本号
PUBSPEC_VERSION=$(grep -E '^version:' pubspec.yaml | head -1 | awk '{print $2}' | cut -d'+' -f1)
PUBSPEC_BUILD=$(grep -E '^version:' pubspec.yaml | head -1 | awk '{print $2}' | cut -d'+' -f2 | sed 's/build-//')

echo "pubspec.yaml:  version=$PUBSPEC_VERSION  build=$PUBSPEC_BUILD"

# 提取 update_manager.dart 中的回退版本
UM_VERSION=$(grep "_fallbackVersion" lib/update_manager.dart | head -1 | grep -oP "'(1\.[0-9]+\.[0-9]+)'" | tr -d "'")
UM_BUILD=$(grep "_fallbackBuild" lib/update_manager.dart | head -1 | grep -oP '=\s*(\d+)' | grep -oP '\d+')

echo "update_manager.dart:  version=$UM_VERSION  build=$UM_BUILD"

# 提取 MainActivity.kt 中的回退版本
MA_VERSION=$(grep "FALLBACK_VERSION" android/app/src/main/kotlin/com/fnthink/notice/MainActivity.kt | head -1 | grep -oP '"(1\.[0-9]+\.[0-9]+)"' | tr -d '"')
MA_BUILD=$(grep "FALLBACK_BUILD" android/app/src/main/kotlin/com/fnthink/notice/MainActivity.kt | head -1 | grep -oP '=\s*(\d+)' | grep -oP '\d+')

echo "MainActivity.kt:  version=$MA_VERSION  build=$MA_BUILD"

# 提取两站清单（T170：cn → version.cn.json，global → version.global.json）中的版本。
# ⚠ 不再拿 version.json 当基准：它已降级为"按站点文件缺失时的只读兜底"，
#   继续让它当裁判就是让影子真值说了算（线上那两份已经漂过两天，见部署手册 4.4）。
VERSION_FILES=(server/data/version.cn.json server/data/version.global.json)
for vf in "${VERSION_FILES[@]}"; do
    if [ ! -f "$vf" ]; then
        echo -e "${RED}❌ 缺按站点清单 $vf（该站会退回旧 version.json 兜底，或读到空清单）${NC}"
        errors=$((errors+1))
        continue
    fi
    v=$(grep '"latestVersion"' "$vf" | head -1 | grep -oP '"(1\.[0-9]+\.[0-9]+)"' | tr -d '"' || true)
    b=$(grep '"latestBuild"' "$vf" | head -1 | grep -oP ':\s*(\d+)' | grep -oP '\d+' || true)
    echo "$vf:  version=$v  build=$b"
    if [ "$PUBSPEC_VERSION" != "$v" ]; then
        echo -e "${RED}❌ pubspec.yaml ($PUBSPEC_VERSION) != $vf ($v)${NC}"
        errors=$((errors+1))
    fi
    if [ "$PUBSPEC_BUILD" != "$b" ]; then
        if [ "$ALLOW_BUILD_AHEAD" = "1" ] && { [ "$PUBSPEC_BUILD" -gt "$b" ] 2>/dev/null; }; then
            echo "ℹ pubspec.yaml build ($PUBSPEC_BUILD) > $vf ($b)（开发期允许领先，发版闸门要求回齐）"
        else
            echo -e "${RED}❌ pubspec.yaml build ($PUBSPEC_BUILD) != $vf ($b)${NC}"
            errors=$((errors+1))
        fi
    fi
done

# 比对
echo ""
echo "--- 一致性检查 ---"

if [ "$PUBSPEC_VERSION" != "$UM_VERSION" ]; then
    echo -e "${RED}❌ pubspec.yaml ($PUBSPEC_VERSION) != update_manager.dart ($UM_VERSION)${NC}"
    errors=$((errors+1))
fi
if [ "$PUBSPEC_VERSION" != "$MA_VERSION" ]; then
    echo -e "${RED}❌ pubspec.yaml ($PUBSPEC_VERSION) != MainActivity.kt ($MA_VERSION)${NC}"
    errors=$((errors+1))
fi

if [ "$PUBSPEC_BUILD" != "$UM_BUILD" ]; then
    echo -e "${RED}❌ pubspec.yaml build ($PUBSPEC_BUILD) != update_manager.dart ($UM_BUILD)${NC}"
    errors=$((errors+1))
fi
if [ "$PUBSPEC_BUILD" != "$MA_BUILD" ]; then
    echo -e "${RED}❌ pubspec.yaml build ($PUBSPEC_BUILD) != MainActivity.kt ($MA_BUILD)${NC}"
    errors=$((errors+1))
fi

# python 探测顺序：先 python 后 python3，并排除 WindowsApps 商店占位 stub（执行即失败）
PY=""
for c in python python3; do
    p=$(command -v "$c" 2>/dev/null) || p=""
    case "$p" in
        *WindowsApps*) p="" ;;
    esac
    if [ -z "$PY" ] && [ -n "$p" ]; then PY="$p"; fi
done

# python 缺失必须报错：sha256 / 官网 i18n / l10n 漏翻三道闸都挂在 $PY 上，
# 静默跳过会让「脚本 exit 0」被误读成「所有闸都过了」。
if [ -z "$PY" ]; then
    echo -e "${RED}❌ 未找到可用的 python（python → python3 均不可用），后三道闸无法执行${NC}"
    errors=$((errors+1))
fi

# ===== N3 传输层校验：两站清单的 sha256 字段完备性（T170 之后不再只看 version.json）=====
# 四个平台均须为 64 位小写十六进制（空串表示该平台不校验，允许但会提示）
for vf in "${VERSION_FILES[@]}"; do
    [ -f "$vf" ] || continue
    if [ -n "$PY" ]; then
        if ! "$PY" - "$vf" <<'EOF'
import json, re, sys
path = sys.argv[1]
data = json.load(open(path, encoding='utf-8-sig'))
sha = data.get('sha256')
if not isinstance(sha, dict):
    print(f"❌ {path} 缺少 sha256 字段（N3 传输层校验）")
    sys.exit(1)
hex64 = re.compile(r'^[0-9a-f]{64}$')
problems, empties = [], []
for k in ('arm64', 'arm32', 'x86_64', 'all'):
    v = sha.get(k)
    if v is None or v == '':
        empties.append(k)
        continue
    if not (isinstance(v, str) and hex64.match(v)):
        problems.append(f"{k}={v!r}")
if problems:
    print(f"❌ {path} 的 sha256 非法（须为 64 位小写十六进制）：{problems}")
    sys.exit(1)
if empties:
    print(f"⚠ {path} 的 sha256 存在但以下平台为空（下载时跳过校验）：{empties}")
print(f"{path} 的 sha256 字段检查通过（4 平台齐全）")
EOF
        then
            echo -e "${RED}❌ $vf 的 sha256 字段检查失败${NC}"
            errors=$((errors+1))
        fi
    fi
done

# ===== N3 续：sha256 与磁盘包按字节交叉校验 + 两站/旧文件一致性 =====
# 工具本体现在默认**两站都验**：站点无关字段必须逐字相同；旧 `version.json` 若还在，
# 也必须与按站点清单一致（漂移即红＝影子真值：它在按站点文件缺失时会被服务端静默读走）。
# 本机有归档/构建产物才按字节比；CI 上没有，工具自己打印"未交叉校验"（不静默、也不判红）。
if [ -n "$PY" ] && { [ -f server/data/version.cn.json ] || [ -f server/data/version.global.json ]; }; then
    if [ ! -f tools/check_apk_sha.py ]; then
        echo -e "${RED}❌ 缺 tools/check_apk_sha.py ⇒ sha256 字节级交叉校验没跑（不是通过，是没跑）${NC}"
        errors=$((errors+1))
    elif ! PYTHONIOENCODING=utf-8 "$PY" tools/check_apk_sha.py; then
        echo -e "${RED}❌ 两站清单与磁盘包/彼此不一致 ⇒ 重新回填（release_local.sh 阶段 3）${NC}"
        errors=$((errors+1))
    fi
fi

# 官网 i18n 覆盖检查：index.html 所有含中文的文本节点/属性，必须能被 i18n.js
# 字典在英文模式下完整翻译（最长 key 优先子串替换模拟）；否则英文用户看到中英混排。
# 官网新增中文内容时必须同步在 i18n.js 登记英文词条（tools/check_site_i18n.py 模拟替换逻辑）。
if [ -n "$PY" ] && [ -f tools/check_site_i18n.py ]; then
    if ! "$PY" tools/check_site_i18n.py; then
        echo -e "${RED}❌ 官网 i18n 覆盖检查失败，请在 server/public/i18n.js 补齐缺失词条${NC}"
        errors=$((errors+1))
    fi
fi

# ===== 文档一致性：README 标注须与服务端依赖 / 实际运行参数同步 =====

# otplib 版本：README 中的标注须与 server/package.json 声明一致
OTPLIB_DECLARED=$(grep -E '"otplib"' server/package.json | head -1 | grep -oP '\^\d+\.\d+\.\d+' || true)
if [ -n "$OTPLIB_DECLARED" ]; then
    if ! grep -q "otplib ($OTPLIB_DECLARED)" README.md || ! grep -q "otplib ($OTPLIB_DECLARED)" README-en.md; then
        echo -e "${RED}❌ README otplib 版本标注与 server/package.json ($OTPLIB_DECLARED) 不一致${NC}"
        errors=$((errors+1))
    fi
fi

# 封禁参数：README 不得再出现「3 次 / 240 小时」旧值（现行为 5 次 / 1 小时，以 server/lib/store.js 为准）
if grep -qE "240 ?小时|240 hours" README.md README-en.md 2>/dev/null; then
    echo -e "${RED}❌ README 仍存在过期封禁参数「3 次/240 小时」，应为「5 次/1 小时」${NC}"
    errors=$((errors+1))
fi

# l10n 漏翻检查：app_zh.arb 与 app_en.arb 的词条键集合必须一致（@metadata 键除外）
if [ -n "$PY" ] && [ -f lib/l10n/arb/app_zh.arb ]; then
    if ! "$PY" - <<'EOF'
import json, sys
zh = {k for k in json.load(open('lib/l10n/arb/app_zh.arb', encoding='utf-8-sig')) if not k.startswith('@')}
en = {k for k in json.load(open('lib/l10n/arb/app_en.arb', encoding='utf-8-sig')) if not k.startswith('@')}
only_zh, only_en = sorted(zh - en), sorted(en - zh)
if only_zh or only_en:
    print(f"❌ l10n 漏翻：仅 zh 有 {only_zh}；仅 en 有 {only_en}")
    sys.exit(1)
print(f"l10n 漏翻检查通过（{len(zh)} 词条）")
EOF
    then
        echo -e "${RED}❌ l10n 漏翻检查失败，请补齐 app_zh.arb / app_en.arb 缺失词条${NC}"
        errors=$((errors+1))
    fi
fi

if [ $errors -eq 0 ]; then
    echo -e "${GREEN}✅ 版本号与文档一致性检查全部通过${NC}"
    exit 0
else
    echo ""
    echo -e "${RED}发现 $errors 处不一致，请在发版前同步更新所有文件${NC}"
    exit 1
fi