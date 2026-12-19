#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""动画状态机静态校验 + 切换规则复现（v1.2.0）。

不靠「我写了状态机」就交差：从 scripts/main.gd 里把真实常量、阈值、
播放入口、输入让位顺序正则抓出来，断言结构不变量；再用同一套阈值在
Python 里复现 _loco_state() 的滞回逻辑，跑一张切换表逐条比对。

用法: python3 tools/verify_anim_fsm.py
输出: [ANIM-FSM-VERIFY] 前缀日志，CI 会回传到 commit。
"""
import os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
GD = os.path.join(ROOT, "scripts", "main.gd")

CHECKS = []
def ck(name, cond, detail=""):
    CHECKS.append((name, bool(cond), detail))


def grab(pat, label, cast=str):
    m = re.search(pat, SRC)
    assert m, f"main.gd 里找不到 {label}（状态机被改坏了？）"
    return cast(m.group(1))


def fn(name):
    """截取一个 GDScript 函数的完整函数体（到下一个顶层 func 为止）。"""
    a = SRC.find("func " + name + "(")
    assert a >= 0, "找不到函数 " + name
    b = SRC.find("\nfunc ", a + 10)
    return SRC[a:b if b > 0 else len(SRC)]


def const_array(name):
    m = re.search(r"const " + name + r" := \[([^\]]*)\]", SRC, re.S)
    assert m, "找不到常量数组 " + name
    return re.findall(r'"([^"]+)"', m.group(1))


def main():
    global SRC
    SRC = open(GD, encoding="utf-8").read()

    # ---------- 1. 常量与阈值
    base = const_array("ANIM_BASE")
    oneshot = const_array("ANIM_ONESHOT")
    clips = const_array("ANIM_CLIPS")
    walk_enter = grab(r"const WALK_ENTER := ([\d.]+)", "WALK_ENTER", float)
    walk_exit = grab(r"const WALK_EXIT := ([\d.]+)", "WALK_EXIT", float)
    run_enter = grab(r"const RUN_ENTER := ([\d.]+)", "RUN_ENTER", float)
    run_exit = grab(r"const RUN_EXIT := ([\d.]+)", "RUN_EXIT", float)
    blend = grab(r"const ANIM_BLEND := ([\d.]+)", "ANIM_BLEND", float)

    ck("基础档恰为 Idle/Walk/Run", base == ["Idle", "Walk", "Run"], str(base))
    ck("一次性状态含跳跃+三段舞蹈",
       oneshot == ["Jump", "Dance_Simple", "Dance_BodyRoll", "Dance_Charleston"], str(oneshot))
    ck("所有状态 clip 都在 GLB 的 8 段里", all(c in clips for c in base + oneshot),
       f"clips={len(clips)}")
    ck("阈值有序且留滞回区间",
       0 < walk_exit < walk_enter < run_exit < run_enter <= 1.0,
       f"we={walk_enter} wx={walk_exit} re={run_enter} rx={run_exit}")
    ck("切换 blend 时间有效", 0.0 < blend < 1.0, f"blend={blend}")

    # ---------- 2. 唯一播放入口：先 stop 再 play
    enter = fn("_anim_enter")
    ck("_anim_enter 里 stop 先于 play",
       enter.find("_anim.stop()") >= 0 and enter.find("_anim.play(") > enter.find("_anim.stop()"),
       f"stop@{enter.find('_anim.stop()')} play@{enter.find('_anim.play(')}")
    ck("_anim_enter 有同状态早退保护", "clip == _anim_state" in enter and "_anim.is_playing()" in enter)
    ck("_anim_enter 单次状态取消循环", "LOOP_NONE" in enter)
    # 全文件里，_anim.play / _anim.stop 只能出现在 _anim_enter 内
    outside = SRC.replace(enter, "")
    # 用负向前瞻排除 _fox_anim（场景狐狸的独立动画，不归角色状态机管）
    ck("无任何绕过入口的直接 _anim.play", not re.search(r"(?<![\w])_anim\.play\(", outside))
    ck("无任何绕过入口的直接 _anim.stop", not re.search(r"(?<![\w])_anim\.stop\(", outside))
    ck("旧散落变量已清除",
       not re.search(r"var _manual_anim|var _last_anim", SRC)
       and not re.search(r"^\s*_manual_anim\s*=|^\\s*_last_anim\s*=", SRC, re.M))

    # ---------- 3. 状态衔接规则
    tick = fn("_tick_anim_state")
    ck("_tick_anim_state 每帧检测单次状态结束",
       "_anim_oneshot and not _anim.is_playing()" in tick and "_anim_finish_oneshot()" in tick)
    ck("_tick_anim_state 驱动基础档切换", "_loco_state()" in tick and "_clip_of(" in tick)
    finish = fn("_anim_finish_oneshot")
    ck("单次结束按实时摇杆重算基础状态",
       "_clip_of(_loco_state())" in finish and "_anim_resume = want" in finish)
    req = fn("_anim_request_oneshot")
    ck("请求单次时记录对应基础状态", "_anim_resume = _clip_of(_loco_state())" in req)
    ck("请求单次时解除锁定", "_anim_locked = false" in req)
    loco = fn("_loco_state")
    ck("基础档由摇杆幅度驱动", "_move.length()" in loco and "_boost" in loco)
    ck("基础档有进/出双阈值滞回",
       all(k in loco for k in ["WALK_ENTER", "WALK_EXIT", "RUN_ENTER", "RUN_EXIT"])
       and "_anim_loco == ST_RUN" in loco and "_anim_loco == ST_WALK" in loco)
    proc = fn("_process")
    ck("_process 开头调用状态机",
       proc.find("_tick_anim_state(delta)") >= 0
       and proc.find("_tick_anim_state(delta)") < proc.find("var moving"))
    ck("位移速度与动画档一致", "3.4 if _anim_loco == ST_RUN else 2.1" in proc)
    ck("_process 里已无旧动画分支", "_anim.play(" not in proc and "_pick_anim(" not in proc)
    imp = fn("_load_character") if "func _load_character(" in SRC else \
          SRC[SRC.find("if _anim != null:"):SRC.find("if _anim != null:") + 900]
    ck("导入时一次性 clip 设为 LOOP_NONE",
       "LOOP_NONE if ANIM_ONESHOT.has(an)" in imp and "LOOP_LINEAR" in imp)
    ck("模型重建后从状态机初始化", "_anim_enter(_clip_of(ST_IDLE), false)" in imp)

    # ---------- 4. UI 按钮 / 触摸输入不冲突
    inp = fn("_input")
    pos_ui = inp.find("_ui_blocks_input(t.position)")
    ck("_input 首判 UI 让位且早于卡片命中",
       pos_ui >= 0 and pos_ui < inp.find("_card_index_at("),
       f"ui@{pos_ui} card@{inp.find('_card_index_at(')}")
    ck("_input 让位时不设 handled（GUI 才能收到 pressed）",
       "if _ui_blocks_input(t.position):\n\t\t\t\treturn" in inp)
    ck("游戏侧消费触摸后设 handled", inp.count("set_input_as_handled()") >= 3)
    uifn = fn("_ui_blocks_input")
    ck("UI 区包含打开面板与四枚功能键",
       "_panel.get_global_rect()" in uifn and "_action_btns" in uifn
       and "_panel.visible" in uifn)
    ck("面板打开时取消进行中手势", "_clear_touch_indices()" in fn("_open_panel"))
    ck("drag 遇面板打开即失效", "if _panel != null and _panel.visible:" in inp)
    callbacks = [fn(n) for n in ["_on_play_anim", "_on_auto_anim", "_on_action", "_on_swap"]]
    ck("所有 UI 回调都不直接播动画", all("_anim.play(" not in c and "_anim.stop(" not in c for c in callbacks))
    ck("面板选动作分流单次/锁定",
       "_anim_request_oneshot(nm)" in callbacks[0] and "_anim_set_locked(nm)" in callbacks[0])
    ck("动作键只改 _boost 不碰动画",
       "_boost = not _boost" in callbacks[2] and "_anim" not in callbacks[2].replace("_anim_state", ""))

    # ---------- 5. 自检与 CI 接线
    st = fn("_self_test_anim_fsm")
    ck("运行时自检覆盖滞回/单次回归/UI 让位",
       "WALK" in st and "ANIM_ONESHOT" in st and "_ui_blocks_input" in st
       and "切换先 stop 再 play" in st and "跳完回 Walk" in st and "跳完舞回 Run" in st)
    ci = open(os.path.join(ROOT, ".github/workflows/build-apk.yml"), encoding="utf-8").read()
    ck("CI 接入了本校验脚本", "python3 tools/verify_anim_fsm.py" in ci)
    ck("CI 断言按摇杆回归 Walk/Run", "resume=(Walk|Run)" in ci)
    ck("CI 断言运行时状态机日志", "[ANIM-FSM-TEST]" in ci or "\\[ANIM-FSM-TEST\\]" in ci)

    # ---------- 6. 用真实阈值复现 _loco_state 的滞回，跑切换表
    IDLE, WALK, RUN = "IDLE", "WALK", "RUN"
    def loco(mag, prev, boost=False):
        if boost and mag > walk_enter:
            return RUN
        if prev == RUN:
            if mag >= run_exit and mag > walk_exit:
                return RUN
            if mag <= walk_exit:
                return IDLE
            return WALK
        if prev == WALK:
            if mag <= walk_exit:
                return IDLE
            if mag >= run_enter:
                return RUN
            return WALK
        if mag >= run_enter:
            return RUN
        if mag > walk_enter:
            return WALK
        return IDLE

    table = [
        # (摇杆幅度, 上一档, boost, 期望, 说明)
        (0.00, IDLE, False, IDLE, "静止待机"),
        (walk_enter, IDLE, False, IDLE, "死区边界仍待机"),
        (0.35, IDLE, False, WALK, "轻推摇杆 → 走路"),
        (run_enter - 0.01, WALK, False, WALK, "未达跑步阈值仍走路"),
        (run_enter, WALK, False, RUN, "满推摇杆 → 跑步"),
        (run_exit, RUN, False, RUN, "松到 0.62 仍在跑步（滞回）"),
        (run_exit - 0.01, RUN, False, WALK, "再松一点 → 走路"),
        (walk_exit - 0.01, RUN, False, IDLE, "摇杆归零 → 待机"),
        (walk_exit + 0.01, WALK, False, WALK, "走路滞回下限"),
        (walk_exit - 0.01, WALK, False, IDLE, "低于下限 → 待机"),
        (0.30, IDLE, True, RUN, "加速键 + 摇杆 → 跑步"),
        (0.00, IDLE, True, IDLE, "加速键但摇杆静止 → 仍待机"),
        (0.90, IDLE, False, RUN, "静止直接满推 → 跑步"),
    ]
    bad = [(mag, prev, bo, want, note, loco(mag, prev, bo))
           for mag, prev, bo, want, note in table if loco(mag, prev, bo) != want]
    ck("切换表逐条符合滞回规则", not bad,
       f"{len(table)} 条，失败 {len(bad)}" + (f" 例:{bad[:2]}" if bad else ""))

    # 边界单调性：任意上一档，幅度增大时档位不许回退
    rank = {IDLE: 0, WALK: 1, RUN: 2}
    mono = True
    for prev in [IDLE, WALK, RUN]:
        seq = [rank[loco(i / 100.0, prev)] for i in range(101)]
        if any(seq[i + 1] < seq[i] for i in range(100)):
            mono = False
    ck("幅度单调增时档位不回退", mono)

    # 单次状态结束 → 回「实时基础状态」而不是无脑 Idle
    resume_cases = [(0.0, IDLE, "Idle"), (0.35, WALK, "Walk"), (0.90, RUN, "Run")]
    def clip_of(s):
        return {IDLE: "Idle", WALK: "Walk", RUN: "Run"}[s]
    ok_resume = all(clip_of(loco(mag, IDLE)) == want for mag, _, want in resume_cases)
    ck("单次结束按实时摇杆回到对应基础状态", ok_resume,
       " / ".join(f"摇杆{mag:.2f}→{want}" for mag, _, want in resume_cases))

    # ---------- 输出
    print("=== 动画状态机静态校验 ===")
    for n, ok, d in CHECKS:
        print(f"  {'OK ' if ok else 'FAIL'} {n:38s} {d}")
    failed = [n for n, ok, _ in CHECKS if not ok]
    print(f"  [ANIM-FSM-VERIFY] checks={len(CHECKS)} passed={len(CHECKS) - len(failed)} "
          f"oneshot={len(oneshot)} base={len(base)} table={len(table)}")
    if failed:
        print("  失败:", failed)
        sys.exit(1)
    print("  动画状态机断言全部通过")


if __name__ == "__main__":
    main()
