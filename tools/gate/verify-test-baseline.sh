#!/usr/bin/env bash
# ============================================================================
# 测试基线可信性自检（P11-40，2026-12-01 轮45）
#
# 为什么要这个脚本：轮43 实测发现「一直报的测试基线 763」是**假数字**——
#   `mvn test`（不带 clean）不清 `target/surefire-reports/`，会累加**已删除测试类**的
#   陈旧报告。实测证据：HEAD 上 `mvn test` 报 763，`mvn clean test` 只有 755，
#   差额 8 条来自源码里早已不存在的 `MerchantApplyServiceTest`(7) +
#   `SettlementMapperScriptParseProbeTest`(1) 的历史报告。
#
# 本脚本做两件事：
#   1) 校验当前 surefire-reports 里**每个报告类都还在源码里**（有陈旧即 FAIL）
#   2) 给出「可信基线」口径提示（必须来自 mvn clean test）
#
# 用法：
#   bash tools/gate/verify-test-baseline.sh          # 只做陈旧检查（秒级）
#   RUN_MVN=1 bash tools/gate/verify-test-baseline.sh # 顺带跑 mvn clean test 并报数（数分钟）
#
# 纪律（写进 HANDOFF）：
#   · **报测试数字一律用 `mvn clean test`**，不要用 `mvn test`（会被陈旧报告污染）
#   · 提交前若测试数字与上次基线差异 > 0 且本次没加/删用例，先跑本脚本查陈旧
# ============================================================================
set -u

cd "$(dirname "$0")/../.." || exit 1

FAILS=0
ok()  { echo "  OK   $1"; }
bad() { echo "  FAIL $1"; FAILS=$((FAILS + 1)); }

REPORTS_DIR="backEnd/target/surefire-reports"

echo "=== 1) surefire 报告与源码测试类对账 ==="
if [ ! -d "$REPORTS_DIR" ]; then
    echo "  SKIP 无 $REPORTS_DIR（还没跑过测试）"
else
    REPORT_N=$(ls -1 "$REPORTS_DIR"/*.txt 2>/dev/null | wc -l | tr -d ' ')
    SRC_N=$(find backEnd/src/test -name '*Test.java' 2>/dev/null | wc -l | tr -d ' ')
    echo "  报告数=$REPORT_N  源码测试类数=$SRC_N"

    # 逐个报告核对类名是否存在于源码
    STALE=$(python - "$REPORTS_DIR" 2>/dev/null <<'PY'
import glob, os, re, sys
reports_dir = sys.argv[1]
srcs = set()
for root, _dirs, files in os.walk('backEnd/src/test'):
    for f in files:
        if f.endswith('.java'):
            srcs.add(f[:-5])
stale = []
for rp in glob.glob(os.path.join(reports_dir, '*.txt')):
    base = os.path.basename(rp)
    m = re.search(r'(?:TEST-)?([\w\.]+)\.txt$', base)
    if not m:
        continue
    cls = m.group(1).split('.')[-1]
    if cls not in srcs:
        stale.append(cls)
print('\n'.join(sorted(set(stale))))
PY
)
    if [ -z "$STALE" ]; then
        ok "无陈旧报告（每份报告都有对应源码测试类）"
    else
        bad "发现陈旧报告（源码已删除的测试类）："
        echo "$STALE" | while read -r c; do [ -n "$c" ] && echo "         - $c"; done
        echo "       → 修复：mvn clean test（会清掉 target/ 重建）"
    fi
fi

echo
echo "=== 2) 可信基线口径 ==="
if [ "${RUN_MVN:-0}" = "1" ]; then
    echo "  运行 mvn clean test（数分钟）..."
    export JAVA_HOME="${JAVA_HOME_OVERRIDE:-D:/jdk_17}"
    export PATH="$JAVA_HOME/bin:$PATH"
    ( cd backEnd && mvn -o clean test -q ) > /tmp/verify-test-baseline-mvn.log 2>&1
    MVN_EXIT=$?
    if [ $MVN_EXIT -ne 0 ]; then
        bad "mvn clean test 退出码 $MVN_EXIT（见 /tmp/verify-test-baseline-mvn.log）"
    else
        TOTAL=$(grep -h "Tests run" "$REPORTS_DIR"/*.txt 2>/dev/null | python -c "
import sys, re
t = f = e = 0
for line in sys.stdin:
    m = re.search(r'Tests run: (\d+), Failures: (\d+), Errors: (\d+)', line)
    if m:
        t += int(m.group(1)); f += int(m.group(2)); e += int(m.group(3))
print('%d %d %d' % (t, f, e))
")
        set -- $TOTAL
        echo "  可信基线：Tests run=$1, Failures=$2, Errors=$3"
        if [ "$2" = "0" ] && [ "$3" = "0" ]; then
            ok "clean 全绿"
        else
            bad "clean 有失败/错误"
        fi
    fi
else
    echo "  ℹ 报测试数字必须用： cd backEnd && mvn -o clean test"
    echo "    （不加 clean 会累加已删除测试类的陈旧报告，得假数字——轮43 实测过）"
    echo "    ℹ 加 RUN_MVN=1 可让本脚本代为运行并报数"
fi

echo
echo "=== 结论 ==="
echo "  FAIL 计数=$FAILS"
[ "$FAILS" -eq 0 ] || exit 1
