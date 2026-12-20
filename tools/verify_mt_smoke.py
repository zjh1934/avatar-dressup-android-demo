#!/usr/bin/env python3
"""mt_smoke.gd 静态校验（纯 Python，不依赖 Godot）。

用法: python3 tools/verify_mt_smoke.py [tools/mt_smoke.gd] [scripts/mt_state.gd] [patched/scripts/main.gd]
输出 [MT-SMOKE-STATIC] checks=N passed=N；任一失败退出码 1。
"""
import re, sys, pathlib

SMOKE = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "tools/mt_smoke.gd")
MT = pathlib.Path(sys.argv[2] if len(sys.argv) > 2 else "scripts/mt_state.gd")
PATCHED = pathlib.Path(sys.argv[3] if len(sys.argv) > 3 else "应用验证/scripts/main.gd")
s, mt, patched = (p.read_text(encoding="utf-8") for p in (SMOKE, MT, PATCHED))

# 去掉注释行与行尾注释，避免文件名里的 "mt_state.gd" 被当成属性访问
code = "\n".join(ln.split("#")[0] for ln in s.splitlines())
consts_mt = set(re.findall(r"^const\s+(\w+)", mt, re.M))
api_mt = set(re.findall(r"^\s*(?:func|const|var)\s+([A-Za-z_]\w*)", mt, re.M))
checks = []


def ck(name, cond, note=""):
    checks.append((name, bool(cond), note))


ck("extends SceneTree（可用 --script 独立运行）", s.startswith("extends SceneTree"))
ck("preload 路径与补丁 MT 常量一致",
   'const MT := preload("res://scripts/mt_state.gd")' in code
   and 'const MT := preload("res://scripts/mt_state.gd")' in patched)
ck("默认 90 帧且 _process 计数到目标帧",
   "const TOTAL_FRAMES := 90" in code and "_target_frames := TOTAL_FRAMES" in code
   and "_frames += 1" in code and "if _frames >= _target_frames:" in code)
ck("6 个 step 分帧注入",
   "const STEPS := 6" in code and all(("\t\t%d:" % i) in s for i in range(1, 7))
   and "_step(_frames)" in code)
ck("6 条规则名与补丁 _self_test_multitouch 一致",
   all(n in s and n in patched for n in [
       "摇杆独立按下", "按住摇杆点按钮不打断", "滑动 UI 不转视角",
       "按钮抬起不影响摇杆", "摇杆松开不影响视角", "模态取消归零且保留 UI 手指"]))
ck("构造真实触摸/鼠标事件类", all(x in code for x in [
    "InputEventScreenTouch.new()", "InputEventScreenDrag.new()", "InputEventMouseMotion.new()"]))
ck("输出 [MT-SMOKE-RULE] / 断言汇总 / [MT-TEST] 同格式",
   "[MT-SMOKE-RULE]" in s and "[MT-SMOKE] rules=" in s and "[MT-TEST] rules=" in s)
ck("退出码 0/1/2 且显式 quit(code)",
   "quit(code)" in code and "_finish(2)" in code and "code = 1" in code and "_quit_code := 0" in s)
ck("无常量二次赋值", "TOTAL_FRAMES = " not in code.split("const TOTAL_FRAMES := 90")[1])
ck("_state 用 Variant 动态访问（不标 RefCounted）", "var _state = null" in code)

code_no_str = re.sub(r'"[^"]*"', '""', code)  # 排除 "res://scripts/mt_state.gd" 这类字面量误报
used = set(re.findall(r"_state\.([A-Za-z_]\w*)", code_no_str))
ck("只调用 mt_state.gd 已有 API", not (used - api_mt), "缺失: %s" % sorted(used - api_mt))
used_consts = set(re.findall(r"MT\.(\w+)", code)) - {"new"}
ck("MT.* 常量都在模块里", not (used_consts - consts_mt), "缺失: %s" % sorted(used_consts - consts_mt))
ck("MT.new() 是唯一构造调用", "MT.new()" in code and code.count("MT.new()") == 1)

ck("不写任何文件、不改 main.gd",
   "FileAccess" not in code and "store_" not in code and "git " not in code
   and "push" not in code and ".patch" not in code.replace("input_layer.patch", ""))
ck("可选 --main-scene 交叉验证且不重复输出 [MT-TEST]",
   "--main-scene" in s and 'if _mode != "main-scene":' in code
   and 'load("res://scenes/Main.tscn")' in code and '_main_root.call("_input", e)' in code)
ck("Callable 注入与补丁 _mt_bind 同式",
   'Callable(self, "_ui_block")' in code and 'Callable(self, "_card_index")' in code
   and 'Callable(self, "_ui_blocks_input")' in patched and 'Callable(self, "_card_index_at")' in patched)
ck("_mt_joy_reset 还原 _look_index（与补丁 _mt_release 一致）",
   "_look_index = saved_look" in code and "_look_index = saved_look" in patched)
ck("伪鼠标屏蔽只 return 不消费",
   "if _drop_mouse:\n\t\t\treturn" in code
   and "set_input_as_handled" not in code)

ok = sum(c for _, c, _ in checks)
for n, c, note in checks:
    print(("  OK  " if c else "  FAIL") + "  " + n + (("  | " + note) if note and not c else ""))
print("[MT-SMOKE-STATIC] checks=%d passed=%d" % (len(checks), ok))
sys.exit(0 if ok == len(checks) else 1)
