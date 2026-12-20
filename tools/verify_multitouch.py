#!/usr/bin/env python3
"""多点触控最小接入 · 静态校验（纯 Python，不依赖 Godot）。

用法: python3 tools/verify_multitouch.py <scripts/main.gd> [基线 scripts/main.gd]
退出码 0 = 全部通过；输出 [MT-VERIFY] checks=N passed=N。
"""
import os, re, sys

GD = sys.argv[1] if len(sys.argv) > 1 else "scripts/main.gd"
BASE = sys.argv[2] if len(sys.argv) > 2 else None
MT = os.path.join(os.path.dirname(GD), "mt_state.gd")
src = open(GD, encoding="utf-8").read()
checks, names = [], []

def ck(name, cond, note=""):
    checks.append(bool(cond)); names.append((name, bool(cond), note))

def fn(name):
    """按 ^func 切块，返回该函数正文（到下一个 ^func 前）。"""
    m = re.search(r'^func\s+' + re.escape(name) + r'\s*\(', src, re.M)
    if not m: return ""
    nxt = re.search(r'^func\s+', src[m.end():], re.M)
    return src[m.start(): m.end() + nxt.start()] if nxt else src[m.start():]

GLUE = ["_mt_bind", "_mt_press", "_mt_drag", "_mt_note_look",
        "_mt_release", "_mt_cancel_modal", "_self_test_multitouch"]
ALLOWED_MT_FNS = set(GLUE + ["_input", "_ready", "_open_panel", "_relayout"])

# 1) 模块文件与残留哨兵
ck("scripts/mt_state.gd 存在", os.path.isfile(MT))
ck("无 class_name 全局类声明", not re.search(r'^class_name\s', open(MT, encoding="utf-8").read(), re.M)
   if os.path.isfile(MT) else False)
ck("上一轮失败重写残留哨兵为 0", not re.search(r'_touch_owner|_mt_touch_|TOUCH_JOY|TOUCH_UI|MultitouchState', src))

# 2) _mt. 访问只落在白名单函数体内
blocks, cur, cur_name = [], [], None
for line in src.splitlines(keepends=True):
    m = re.match(r'^func\s+([A-Za-z_]\w*)\s*\(', line)
    if m:
        if cur_name: blocks.append((cur_name, "".join(cur)))
        cur_name, cur = m.group(1), [line]
    elif cur_name: cur.append(line)
if cur_name: blocks.append((cur_name, "".join(cur)))
viol = [n for n, b in blocks if "_mt." in b and n not in ALLOWED_MT_FNS]
ck("_mt. 访问不越界", not viol, "越界函数: %s" % viol)
ck("7 个粘合函数齐全", all(fn(n) for n in GLUE))

inp = fn("_input")
# 3) 既有 verify_anim_fsm.py 的字面量断言必须仍然成立
ck("_input 首判 UI 让位早于卡片命中",
   0 <= inp.find("_ui_blocks_input(t.position)") < inp.find("_card_index_at(t.position)"))
ck("UI 让位时不设 handled", "if _ui_blocks_input(t.position):\n\t\t\t\treturn" in inp)
ck("游戏侧消费触摸后设 handled (>=3)", inp.count("set_input_as_handled()") >= 3)
ck("drag 遇面板打开即失效", "if _panel != null and _panel.visible:" in inp)

# 4) Callable 注入指向真实存在的函数
bind = fn("_mt_bind")
ck("ui_block_fn 注入 _ui_blocks_input", 'Callable(self, "_ui_blocks_input")' in bind and bool(fn("_ui_blocks_input")))
ck("card_index_fn 注入 _card_index_at", 'Callable(self, "_card_index_at")' in bind and bool(fn("_card_index_at")))
ck("_mt_bind 幂等构造", "if _mt == null:" in bind and "_mt = MT.new()" in bind)

# 5) 摇杆复位唯一入口，且修正基线函数连带清视角
rel = fn("_mt_release")
ck("_mt_release 中 _clear_touch_indices 调一次", rel.count("_clear_touch_indices()") == 1)
ck("摇杆复位后还原 _look_index", "_look_index = saved_look" in rel)

# 6) 伪鼠标屏蔽：只 return，不饿死 GUI
ck("伪鼠标屏蔽守卫存在", "event is InputEventMouseMotion or event is InputEventMouseButton" in inp and "_mt.drop_mouse" in inp)
guard = inp.split("if event is InputEventScreenTouch:")[0]
ck("屏蔽分支不调 set_input_as_handled", "set_input_as_handled()" not in guard)

# 7) 接入点：既有自检保留 + 新增自检追加 + 模态取消两处
rd, op, rl = fn("_ready"), fn("_open_panel"), fn("_relayout")
ck("_ready 保留换装/动画自检并追加 MT 自检",
   "_self_test_outfit()" in rd and "_self_test_anim_fsm()" in rd and "_self_test_multitouch()" in rd)
ck("_open_panel 保留基线清索引并加模态取消",
   "_clear_touch_indices()" in op and "_mt_cancel_modal()" in op)
ck("_relayout 加模态取消与区域重注",
   "_mt_cancel_modal()" in rl and "joy_rect" in rl and "look_rect" in rl)
ck("preload 与实例变量就位",
   'const MT := preload("res://scripts/mt_state.gd")' in src and "var _mt: RefCounted = null" in src)

# 8) 6 条运行时自检断言都在
st = fn("_self_test_multitouch")
ck("6 条运行时自检齐全", all(("①②③④⑤⑥"[i]) in st for i in range(6)) and "[MT-TEST] rules=" in st)
ck("自检跑完复位玩家可见状态", "saved_move" in st and "saved_yaw" in st and "saved_panel" in st)

# 9) 基线其余函数未变（复用 fn_fingerprint 思路，独立实现）
if BASE and os.path.isfile(BASE):
    def fp(text):
        out, cur, nm = {}, [], None
        for line in text.splitlines(keepends=True):
            m = re.match(r'^func\s+([A-Za-z_]\w*)\s*\(', line)
            if m:
                if nm: out[nm] = "\n".join(x.rstrip() for x in "".join(cur).strip().splitlines())
                nm, cur = m.group(1), [line]
            elif nm: cur.append(line)
        if nm: out[nm] = "\n".join(x.rstrip() for x in "".join(cur).strip().splitlines())
        return out
    a, b = fp(open(BASE, encoding="utf-8").read()), fp(src)
    allow = {"_input", "_ready", "_open_panel", "_relayout"}
    drift = [k for k in a if k not in set(GLUE) and k in b and a[k] != b[k] and k not in allow]
    ck("基线其余函数块逐字节未变", not drift, "漂移: %s" % drift)

ok = sum(checks)
for n, c, note in names:
    print(("  OK  " if c else "  FAIL") + "  " + n + (("  | " + note) if note and not c else ""))
print("[MT-VERIFY] checks=%d passed=%d" % (len(checks), ok))
sys.exit(0 if ok == len(checks) else 1)
