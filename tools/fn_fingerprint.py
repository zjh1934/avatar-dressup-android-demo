#!/usr/bin/env python3
"""函数块指纹：在不整文件重写的前提下，证明 main.gd 接入多点触控后「其余代码未变」。

用法:
    python3 tools/fn_fingerprint.py --save 基线指纹.json   # 在干净基线上跑，落盘指纹
    python3 tools/fn_fingerprint.py --check 基线指纹.json   # 接入后跑，比对
退出码 0 = 允许变动函数之外的所有函数块完全一致。

允许变动白名单（接入 mt_state.gd 唯一会碰的函数）:
    _input, _ready, _open_panel, _relayout
新增符号（基线里不存在，允许出现）:
    _mt_bind, _mt_press, _mt_drag, _mt_note_look, _mt_release,
    _mt_cancel_modal, _self_test_multitouch
"""
import argparse, hashlib, json, re, sys

FUNC_RE = re.compile(r'^func\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(')
ALLOWED_CHANGED = {"_input", "_ready", "_open_panel", "_relayout"}
ALLOWED_NEW = {"_mt_bind", "_mt_press", "_mt_drag", "_mt_note_look",
               "_mt_release", "_mt_cancel_modal", "_self_test_multitouch"}


def split_blocks(lines):
    """返回 [(函数名, 起始行号, 结束行号, 块正文)]。缩进 func 视为内部类/局部，不单独成块。"""
    blocks, cur, start, name = [], [], 0, None
    for i, ln in enumerate(lines, 1):
        if FUNC_RE.match(ln):
            if name is not None:
                blocks.append((name, start, i - 1, "".join(cur)))
            name, cur, start = FUNC_RE.match(ln).group(1), [ln], i
        elif name is not None:
            cur.append(ln)
    if name is not None:
        blocks.append((name, start, len(lines), "".join(cur)))
    return blocks


def fingerprint(path):
    with open(path, encoding="utf-8") as f:
        lines = f.readlines()
    out = {}
    for name, s, e, body in split_blocks(lines):
        # 归一：去行尾空白，避免纯格式差异误报
        norm = "\n".join(x.rstrip() for x in body.strip().splitlines())
        out[name] = {"sha256": hashlib.sha256(norm.encode()).hexdigest(),
                     "lines": [s, e], "len": len(norm.splitlines())}
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("main_gd", help="待检查（或基线）的 scripts/main.gd")
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--save", help="把指纹写入该 json")
    g.add_argument("--check", help="与该 json 中的基线指纹比对")
    a = ap.parse_args()

    fp = fingerprint(a.main_gd)
    if a.save:
        with open(a.save, "w", encoding="utf-8") as f:
            json.dump(fp, f, ensure_ascii=False, indent=1, sort_keys=True)
        print(f"[FN-FP] saved funcs={len(fp)} -> {a.save}")
        return 0

    with open(a.check, encoding="utf-8") as f:
        base = json.load(f)
    changed, missing, bad, new = [], [], [], []
    for name, info in fp.items():
        if name in ALLOWED_NEW:
            new.append(name)
            continue
        if name not in base:
            bad.append(f"未登记的新增函数 {name}（行 {info['lines']}）")
            continue
        if base[name]["sha256"] != info["sha256"]:
            if name in ALLOWED_CHANGED:
                changed.append(name)
            else:
                bad.append(f"非白名单函数被改动: {name}（基线行 {base[name]['lines']} -> 现行 {info['lines']}）")
    for name in base:
        if name not in fp:
            missing.append(name)

    print(f"[FN-FP] baseline_funcs={len(base)} current_funcs={len(fp)}")
    print(f"[FN-FP] allowed_changed={sorted(changed)} new={sorted(new)}")
    if missing:
        print(f"[FN-FP] MISSING funcs={sorted(missing)}")
    if bad:
        print(f"[FN-FP] VIOLATION count={len(bad)}")
        for b in bad:
            print(f"  - {b}")
        return 1
    print("[FN-FP] OK 基线其余函数块逐字节未变")
    return 0


if __name__ == "__main__":
    sys.exit(main())
