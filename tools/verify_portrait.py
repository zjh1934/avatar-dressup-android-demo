#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""竖屏布局静态校验 + 布局示意图。

不靠「我在代码里写了竖屏」就交差：
从 scripts/main.gd 的 _layout() 竖屏分支里把真实公式正则抓出来，
解算成 720×1280 的具体矩形，再做 10 条不重叠/不越界/可点按断言，
最后画一张分区示意图 `tools/art_v2/竖屏布局示意图.png`。

用法: python3 tools/verify_portrait.py
"""
import re, os, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
GD = os.path.join(ROOT, "scripts", "main.gd")
OUT = os.path.join(ROOT, "tools", "art_v2", "竖屏布局示意图.png")

FONT_CANDIDATES = [
    "/usr/share/fonts/truetype/wqy/wqy-microhei.ttc",
    "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc",
]
def font(sz):
    for p in FONT_CANDIDATES:
        if os.path.exists(p):
            return ImageFont.truetype(p, sz)
    return ImageFont.load_default()


def grab(src, pat, label, cast=float):
    m = re.search(pat, src)
    assert m, f"main.gd 里找不到 {label}（布局表被改坏了？）"
    return cast(m.group(1))


def main():
    t = open(GD, encoding="utf-8").read()
    W = grab(t, r"const DESIGN_W := ([\d.]+)", "DESIGN_W")
    H = grab(t, r"const DESIGN_H := ([\d.]+)", "DESIGN_H")
    assert W < H, "设计基准仍是横屏"
    assert (W, H) == (720.0, 1280.0), f"竖屏设计基准漂移: {W}x{H}"

    # 只取 _layout() 的竖屏分支，避免抓到横屏兜底的数值
    a = t.index("func _layout() -> Dictionary:")
    b = t.index("# 横屏兜底", a)
    s = t[a:b]

    joy_x = grab(s, r'"joy": Vector2\(([\d.]+),', "joy.x")
    joy_dy = grab(s, r'"joy": Vector2\([\d.]+, _vh - ([\d.]+)\)', "joy.y 偏移")
    joy_sz = grab(s, r'"joy_size": ([\d.]+)', "joy_size")

    btn_dy = grab(s, r'"btn_y": _vh - ([\d.]+)', "btn_y 偏移")
    btn_h = grab(s, r'"btn_h": ([\d.]+)', "btn_h")
    btn_gap = grab(s, r'"btn_gap": ([\d.]+)', "btn_gap")
    # 按钮宽度在 GDScript 里是自适应公式；这里复现同一公式，并锁住公式本身没被改坏
    btn_formula = r'clampf\(\(_vw - joy_r - 32\.0 - 24\.0\) / 4\.0, 110\.0, 200\.0\)'
    assert re.search(btn_formula, s), "main.gd 里按钮自适应公式被改坏或删掉"
    joy_r = 164.0
    btn_x0 = joy_r + 16.0
    btn_w = min(200.0, max(110.0, (W - joy_r - 32.0 - 24.0) / 4.0))

    strip_x = grab(s, r'"strip": Rect2\(([\d.]+),', "strip.x")
    strip_dy = grab(s, r'"strip": Rect2\([\d.]+, _vh - ([\d.]+)', "strip.y 偏移")
    strip_dw = grab(s, r'"strip": Rect2\([\d.]+, _vh - [\d.]+, _vw - ([\d.]+)', "strip.w 偏移")
    strip_h = grab(s, r'_vw - [\d.]+, ([\d.]+)\)', "strip.h")

    cols = grab(s, r'"cols": (\d+)', "cols", int)
    rows = grab(s, r'"rows": (\d+)', "rows", int)
    card_gap = grab(s, r'"card_gap": ([\d.]+)', "card_gap")
    card_head = grab(s, r'"card_head": ([\d.]+)', "card_head")

    panel_x = grab(s, r'"panel": Rect2\(([\d.]+),', "panel.x")
    panel_fy = grab(s, r'"panel": Rect2\([\d.]+, _vh \* ([\d.]+)', "panel.y 系数")
    panel_dw = grab(s, r'_vh \* [\d.]+, _vw - ([\d.]+)', "panel.w 偏移")
    panel_fh = grab(s, r'_vw - [\d.]+, _vh \* ([\d.]+)\)', "panel.h 系数")

    look_x = grab(s, r'"look_zone": Rect2\(([\d.]+),', "look.x")
    look_y = grab(s, r'"look_zone": Rect2\([\d.]+, ([\d.]+),', "look.y")
    look_dh = grab(s, r'_vw, _vh - ([\d.]+)\)', "look.h 偏移")

    cam_dist = grab(s, r'"cam_dist": ([\d.]+)', "cam_dist")
    view_shift = grab(s, r'"view_shift": ([\d.]+)', "view_shift")
    face_shift = grab(s, r'"face_shift": ([\d.]+)', "face_shift")

    # ---- 解算成 720×1280 的实际矩形
    joy = (joy_x, H - joy_dy, joy_x + joy_sz, H - joy_dy + joy_sz)
    btn_y = H - btn_dy
    btns = [(btn_x0 + i * (btn_w + btn_gap), btn_y,
             btn_x0 + i * (btn_w + btn_gap) + btn_w, btn_y + btn_h) for i in range(4)]
    strip = (strip_x, H - strip_dy, W - strip_dw, H - strip_dy + strip_h)
    panel = (panel_x, H * panel_fy, W - panel_dw, H * panel_fy + H * panel_fh)
    look = (look_x, look_y, W, H - look_dh)
    cw = (strip[2] - strip[0] - 16.0 - card_gap * (cols - 1)) / cols
    ch = (strip[3] - strip[1] - card_head - card_gap * (rows - 1)) / rows

    def overlap(a, b):
        return not (a[2] <= b[0] or b[2] <= a[0] or a[3] <= b[1] or b[3] <= a[1])

    checks = []
    def ck(name, cond, detail=""):
        checks.append((name, bool(cond), detail))

    ck("设计基准 720×1280 竖屏", (W, H) == (720.0, 1280.0), f"{W:.0f}×{H:.0f}")
    ck("卡片条不压摇杆", strip[3] <= joy[1], f"strip.bottom={strip[3]:.0f} ≤ joy.top={joy[1]:.0f}")
    ck("卡片条不压功能键", strip[3] <= btn_y, f"btn.y={btn_y:.0f}")
    ck("摇杆不压功能键", joy[2] <= btns[0][0], f"joy.right={joy[2]:.0f} ≤ btn.x0={btns[0][0]:.0f}")
    ck("摇杆完整在屏内", joy[3] <= H and joy[0] >= 0, f"joy.bottom={joy[3]:.0f} ≤ {H:.0f}")
    ck("四枚按钮不越右边界", btns[-1][2] <= W, f"last.right={btns[-1][2]:.0f} ≤ {W:.0f}")
    ck("底部操作区不溢出", btn_y + btn_h <= H, f"btn.bottom={btn_y+btn_h:.0f}")
    ck("编辑面板保留 ≥35% 上半屏看人", panel[1] >= H * 0.35 and panel[3] <= H,
       f"panel.top={panel[1]:.0f} ({panel[1]/H*100:.0f}%)")
    ck("编辑面板横向不越界", panel[0] >= 0 and panel[2] <= W, f"{panel[0]:.0f}..{panel[2]:.0f}")
    ck("转视角区不碰卡片/摇杆/按钮",
       not overlap(look, strip) and not overlap(look, joy) and all(not overlap(look, b) for b in btns),
       f"look.bottom={look[3]:.0f} < strip.top={strip[1]:.0f}")
    ck("卡片 2×4 且单格 ≥140px 好点", cols * rows >= 8 and cw >= 140.0,
       f"{cols}×{rows}, 格 {cw:.0f}×{ch:.0f}")
    ck("相机下移让人落在上半屏", view_shift >= 0.4 and face_shift > 0,
       f"dist={cam_dist} shift={view_shift} face={face_shift}")
    # 换到 1080 宽屏，自适应公式仍必须让四枚按钮落在屏内且铺开
    bw1080 = min(200.0, max(110.0, (1080.0 - joy_r - 32.0 - 24.0) / 4.0))
    ck("1080 宽屏按钮仍自适应且不越界",
       btn_x0 + 4 * bw1080 + 3 * btn_gap <= 1080.0 and bw1080 > btn_w,
       f"720宽 btn_w={btn_w:.0f} → 1080宽 btn_w={bw1080:.0f}")

    print("=== 竖屏布局校验（720×1280） ===")
    for n, ok, d in checks:
        print(f"  {'OK ' if ok else 'FAIL'} {n:32s} {d}")
    failed = [n for n, ok, _ in checks if not ok]
    if failed:
        print("  失败:", failed)
        sys.exit(1)

    # ---- 画布局示意图
    S = 1.0
    iw, ih = int(W * S), int(H * S)
    im = Image.new("RGB", (iw, ih), "#0b1017")
    d = ImageDraw.Draw(im, "RGBA")
    f14, f16, f20, f12 = font(14), font(16), font(20), font(12)

    # 3D 视口背景
    d.rectangle([0, 100, iw, strip[1]], fill=(22, 34, 48, 255))
    for gy in range(120, int(strip[1]), 60):
        d.line([(0, gy), (iw, gy)], fill=(38, 56, 72, 90), width=1)
    for gx in range(0, iw, 60):
        d.line([(gx, 100), (gx, int(strip[1]))], fill=(38, 56, 72, 90), width=1)

    # 简化人形：落在视口上部（相机下移的结果）
    cx, top = int(W / 2), 150
    d.ellipse([cx - 22, top, cx + 22, top + 44], fill=(143, 227, 192, 235))
    d.line([(cx, top + 44), (cx, top + 210)], fill=(143, 227, 192, 235), width=12)
    d.line([(cx, top + 70), (cx - 78, top + 150)], fill=(143, 227, 192, 235), width=9)
    d.line([(cx, top + 70), (cx + 78, top + 150)], fill=(143, 227, 192, 235), width=9)
    d.line([(cx, top + 210), (cx - 52, top + 355)], fill=(143, 227, 192, 235), width=11)
    d.line([(cx, top + 210), (cx + 52, top + 355)], fill=(143, 227, 192, 235), width=11)
    d.text((24, 130), "3D 视口 · 人物取景", font=f16, fill=(200, 224, 236, 255))
    d.text((24, 156), f"相机下移 {view_shift:.2f}m / 距离 {cam_dist}m → 人不被卡片条挡", font=f12,
           fill=(127, 151, 168, 255))

    # 顶部 HUD
    d.rectangle([0, 0, iw, 100], fill=(14, 22, 30, 245))
    d.text((16, 8), "写实真人 · 跑跳跳舞 · 捏脸换装 · v1.1.0", font=f14, fill=(180, 205, 220, 255))
    d.text((iw - 110, 8), "-- FPS", font=f14, fill=(143, 227, 192, 255))
    d.text((16, 32), "当前：都市·男 · 动作:自动 · 肤色:自然", font=f12, fill=(232, 240, 246, 235))
    d.rectangle([16, 62, iw - 16, 92], outline=(255, 214, 140, 120), width=1)
    d.text((iw // 2 - 60, 68), "Toast 提示", font=f12, fill=(255, 214, 140, 200))

    # 编辑面板（打开时，虚线示意）
    px0, py0, px1, py1 = [int(v) for v in panel]
    d.rectangle([px0, py0, px1, py1], fill=(64, 120, 150, 14), outline=(143, 207, 232, 150), width=2)
    for yy in range(py0 + 14, py1, 22):
        d.line([(px0 + 4, yy), (px0 + 16, yy)], fill=(143, 207, 232, 150), width=2)
        d.line([(px1 - 16, yy), (px1 - 4, yy)], fill=(143, 207, 232, 150), width=2)
    d.text((px0 + 24, py0 + 18), "编辑面板 · 仅打开时出现（捏脸 / 换装 / 动作 / 角色）", font=f16,
           fill=(190, 226, 244, 255))
    d.text((px0 + 24, py0 + 46), "关闭时此区域全透明；打开时占下半屏 52%，上半屏仍看得到模特", font=f12,
           fill=(160, 196, 216, 230))

    # 卡片条 2×4
    sx0, sy0, sx1, sy1 = [int(v) for v in strip]
    d.rectangle([sx0, sy0, sx1, sy1], fill=(10, 18, 26, 245), outline=(50, 78, 96, 255), width=2)
    d.text((sx0 + 10, sy0 + 4), "人物卡 / 服装卡 · 2 行 4 列", font=f12, fill=(143, 227, 192, 255))
    names = ["都市·男", "备选角色", "炭灰风衣", "周末卫衣", "户外夹克", "夜行黑", "奶油针织", "暖冬大衣"]
    for i in range(8):
        c, r = i % cols, i // cols
        gx = sx0 + 8 + c * (cw + card_gap)
        gy = sy0 + card_head + r * (ch + card_gap)
        col = (20, 44, 54, 255) if i == 0 else (26, 38, 48, 255)
        d.rectangle([gx, gy, gx + cw, gy + ch], fill=col,
                    outline=(143, 227, 192, 255) if i == 0 else (64, 86, 102, 200), width=2)
        d.text((gx + cw / 2 - 32, gy + ch / 2 - 12), names[i], font=f12, fill=(224, 236, 242, 255))

    # 摇杆
    jx0, jy0, jx1, jy1 = [int(v) for v in joy]
    d.ellipse([jx0, jy0, jx1, jy1], fill=(12, 24, 32, 225), outline=(70, 100, 118, 255), width=2)
    d.ellipse([jx0 + 42, jy0 + 42, jx0 + 98, jy0 + 98], fill=(143, 227, 192, 235))
    d.text((jx0 + 24, jy1 + 6), "摇杆", font=f12, fill=(160, 190, 205, 255))

    # 功能键
    for i, (x0, y0, x1, y1) in enumerate(btns):
        d.rounded_rectangle([int(x0), int(y0), int(x1), int(y1)], radius=8,
                            fill=(26, 46, 58, 250), outline=(143, 227, 192, 200), width=2)
        d.text((int(x0) + 38, int(y0) + 20), ["动作", "捏脸", "换装", "角色"][i], font=f16,
               fill=(224, 240, 246, 255))

    # 尺寸标注
    d.line([(iw - 10, 100), (iw - 10, sy0)], fill=(255, 214, 140, 180), width=2)
    d.text((iw - 150, 400), "3D 视口", font=f14, fill=(255, 214, 140, 230))
    d.text((16, ih - 22), "竖屏 9:16 · 720×1280 · 底部 430px 操作区 · 单手可达", font=f12,
           fill=(127, 151, 168, 235))

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    im.save(OUT)
    print("  写出", OUT)
    print(f"  分区: HUD 0~100 / 3D 100~{strip[1]:.0f} / 卡片 {strip[1]:.0f}~{strip[3]:.0f} / 摇杆+按钮 {btn_y:.0f}~{btn_y+btn_h:.0f}")
    print("  竖屏布局断言全部通过")


if __name__ == "__main__":
    main()
