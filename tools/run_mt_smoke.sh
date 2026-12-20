#!/usr/bin/env bash
# Godot 4.3 headless 多点触控冒烟 · 运行包装
#   ./tools/run_mt_smoke.sh <已应用 input_layer.patch 的工程目录> [日志路径]
# 环境变量:
#   GODOT=godot4               Godot 4.3 可执行文件
#   SMOKE_SCRIPT=res://tools/mt_smoke.gd   脚本位置（也可给绝对路径）
#   MT_SMOKE_MAIN=1            额外加载主场景做粘合层交叉验证
#   MT_FRAMES=90               帧数（脚本内部默认 90）
set -u
PROJ="${1:-}"
LOG="${2:-mt_smoke.log}"
GODOT="${GODOT:-godot4}"
SMOKE_SCRIPT="${SMOKE_SCRIPT:-res://tools/mt_smoke.gd}"
FRAMES="${MT_FRAMES:-90}"

if [ -z "$PROJ" ]; then
  echo "用法: $0 <已打补丁的工程目录> [日志路径]" >&2
  exit 2
fi
if ! command -v "$GODOT" >/dev/null 2>&1; then
  echo "[MT-SMOKE] ERROR 找不到 Godot 4.3: $GODOT" | tee "$LOG"
  exit 2
fi

ARGS=(--headless --path "$PROJ" --script "$SMOKE_SCRIPT" -- --frames="$FRAMES")
[ "${MT_SMOKE_MAIN:-0}" = "1" ] && ARGS+=(--main-scene)

echo "[MT-SMOKE] cmd: $GODOT ${ARGS[*]}"
"$GODOT" "${ARGS[@]}" 2>&1 | tee "$LOG"
RC=${PIPESTATUS[0]}

# 逐条预期日志断言
FAIL=0
must() {
  if ! grep -qE "$1" "$LOG"; then
    echo "[MT-SMOKE] FAIL 缺预期日志: $1"
    FAIL=1
  fi
}
must '^\[MT-SMOKE\] mode='
must "^\[MT-SMOKE\] frames=$FRAMES drift_frames=0"
must '^\[MT-SMOKE\] rules=6 passed=6 failed=0'
must '^\[MT-SMOKE-RULE\] ① 摇杆独立按下 PASS'
must '^\[MT-SMOKE-RULE\] ② 按住摇杆点按钮不打断 PASS'
must '^\[MT-SMOKE-RULE\] ③ 滑动 UI 不转视角 PASS'
must '^\[MT-SMOKE-RULE\] ④ 按钮抬起不影响摇杆 PASS'
must '^\[MT-SMOKE-RULE\] ⑤ 摇杆松开不影响视角 PASS'
must '^\[MT-SMOKE-RULE\] ⑥ 模态取消归零且保留 UI 手指 PASS'

# [MT-TEST] 行：standalone 由脚本输出 rules=6，main-scene 由主场景自检输出 rules=9；
# 统一要求 rules 与 passed 相等且都 > 0
python3 - "$LOG" <<'PY' || FAIL=1
import re, sys
lines = open(sys.argv[1], encoding="utf-8", errors="replace").read().splitlines()
found = []
for ln in lines:
    m = re.search(r'\[MT-TEST\] rules=(\d+) passed=(\d+)', ln)
    if m:
        found.append((int(m.group(1)), int(m.group(2)), ln))
if not found:
    print("[MT-SMOKE] FAIL 没有 [MT-TEST] 行")
    sys.exit(1)
for r, p, ln in found:
    if r == 0 or r != p:
        print("[MT-SMOKE] FAIL [MT-TEST] 断言未全过: " + ln)
        sys.exit(1)
print("[MT-SMOKE] OK [MT-TEST] 行 %d 条，rules==passed" % len(found))
PY

# 脚本自报退出码与进程退出码一致
if ! grep -qE '^\[MT-SMOKE\] exit_code=0' "$LOG"; then
  echo "[MT-SMOKE] FAIL 脚本未自报 exit_code=0"
  FAIL=1
fi
if [ "$RC" -ne 0 ] || [ "$FAIL" -ne 0 ]; then
  echo "[MT-SMOKE] RESULT FAIL godot_rc=$RC log_fail=$FAIL"
  exit 1
fi
echo "[MT-SMOKE] RESULT PASS godot_rc=0 frames=$FRAMES"
exit 0
