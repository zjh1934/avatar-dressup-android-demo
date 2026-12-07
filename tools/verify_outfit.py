#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""验证「衣服真的换得上」，不靠嘴说。

检查三件事：
  1. cards.json / PNG 内嵌的每个 id 都能找到 assets/art/atlas_<id>.bin
  2. 8 张 atlas 的**正面窗口**（圆柱 UV u 0.60..0.90，玩家实际看到的部分）
     两两平均绝对差 > MIN_DIFF —— 保证每套衣服看起来不一样
  3. 同一张 atlas 上按 14 槽画「无 / 轻装 / 重装」叠色层，
     正面窗口像素确实变化 —— 保证点部位按钮有反馈

输出 tools/art_v2/换装验证.png：左边 8 套正面，右边 同一套的 无/轻装/重装。
用法: python3 tools/verify_outfit.py
"""
import json, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
ART = os.path.join(ROOT, "assets", "art")
OUT = os.path.join(ROOT, "tools", "art_v2")
MIN_DIFF = 8.0

sys.path.insert(0, HERE)
from build_cards import read_payload


def front(img):
    """圆柱 UV 正面窗口 u 0.60..0.90 → x 614..922"""
    a = np.asarray(img.convert("RGB")).astype(np.float32)
    return a[:, 614:922]


def outfit_overlay(base, slots, strength):
    """复刻 main.gd::_compose_look_texture 的 14 槽叠色（可见度已提高）。"""
    a = np.asarray(base.convert("RGB")).astype(np.float32).copy()
    schema = json.load(open(os.path.join(ROOT, "assets", "config", "avatar_schema.json"), encoding="utf-8"))
    tc = np.array([62.0, 66.0, 72.0]); bc = np.array([38.0, 44.0, 52.0]); sc = np.array([28.0, 30.0, 34.0])
    for i, s in enumerate(schema["wardrobe_slots"]):
        st = slots[i] if i < len(slots) else 0
        if st <= 0: continue
        k = s["k"]
        if k == "makeup": continue
        if k in ("haircut", "headwear"): c = np.array([28.0, 22.0, 20.0])
        elif k == "glasses": c = np.array([22.0, 24.0, 30.0])
        elif k in ("pants", "skirt"): c = bc
        elif k in ("shoes", "socks"): c = sc
        elif k in ("jewelry", "accessory"): c = np.array([198.0, 166.0, 98.0])
        elif k == "bodyface": c = bc
        else: c = tc
        alpha = (0.42 if k in ("glasses", "accessory", "jewelry", "gloves") else 0.20) * st * strength
        x, y, w, h = s["uv"]
        x, y, w, h = int(x), int(y), int(w), int(h)
        y = min(y, 1024); h = min(h, 1024 - y); x = min(x, 1024); w = min(w, 1024 - x)
        if w <= 0 or h <= 0: continue
        a[y:y+h, x:x+w] = a[y:y+h, x:x+w] * (1 - alpha) + c * alpha
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGB")


def main():
    cfg = json.load(open(os.path.join(ROOT, "assets", "cards", "cards.json"), encoding="utf-8"))
    ids, imgs = [], []
    print("=== 1) 卡片 id → atlas 文件 ===")
    for c in cfg["cards"]:
        cid = c["id"]
        p = os.path.join(ART, f"atlas_{cid}.bin")
        ok = os.path.exists(p) and os.path.getsize(p) > 10000
        # 运行时真正读的是 PNG tEXt 里的 id
        png = os.path.join(ROOT, "assets", "cards", c["image"])
        if os.path.exists(png):
            d = read_payload(png)
            ok = ok and d["id"] == cid
        print(f"  {'OK ' if ok else 'FAIL'} {c['image']:24s} id={cid:16s} atlas={'有' if os.path.exists(p) else '缺'}")
        if not ok: sys.exit(1)
        ids.append(cid)
        imgs.append(Image.open(p).convert("RGB"))

    print("\n=== 2) 8 套衣服正面窗口差异（必须 > %.0f） ===" % MIN_DIFF)
    F = [front(im) for im in imgs]
    worst = (1e9, "", "")
    for i in range(len(F)):
        row = []
        for j in range(len(F)):
            d = float(np.abs(F[i] - F[j]).mean()) if i != j else 0.0
            row.append(d)
            if i < j and d < worst[0]: worst = (d, ids[i], ids[j])
        print(f"  {ids[i]:16s} " + " ".join(f"{x:5.1f}" for x in row))
    print(f"  最小两两差异 = {worst[0]:.2f}  在 {worst[1]} / {worst[2]}")
    if worst[0] < MIN_DIFF:
        print("  FAIL：有两套衣服长得太像，玩家看不出换装"); sys.exit(1)

    print("\n=== 3) 点部位按钮「无 → 轻装 → 重装」是否有可见变化 ===")
    base = imgs[0]
    n = 14
    a0 = front(outfit_overlay(base, [0]*n, 1.0))
    a1 = front(outfit_overlay(base, [1]*n, 1.0))
    a2 = front(outfit_overlay(base, [2]*n, 1.0))
    d1 = float(np.abs(a0 - a1).mean()); d2 = float(np.abs(a1 - a2).mean())
    print(f"  无→轻装 差异 {d1:.2f}   轻装→重装 差异 {d2:.2f}")
    if d1 < 2.0 or d2 < 2.0:
        print("  FAIL：部位切换看不出变化"); sys.exit(1)

    # 对照图：上两行 8 套，第三行 无/轻装/重装
    try: font = ImageFont.truetype("/usr/share/fonts/truetype/wqy/wqy-microhei.ttc", 15)
    except Exception: font = ImageFont.load_default()
    CW, CH = 190, 320
    sheet = Image.new("RGB", (CW * 4, CH * 2 + 190), (14, 16, 20))
    d = ImageDraw.Draw(sheet)
    d.text((10, 6), "8 套衣服 · 圆柱 UV 正面窗口（玩家实际看到的部分）", font=font, fill=(225, 232, 238))
    for i, im in enumerate(imgs):
        fr = Image.fromarray(F[i].astype(np.uint8)).resize((CW - 8, CH - 24), Image.LANCZOS)
        x = (i % 4) * CW + 4; y = 28 + (i // 4) * CH
        sheet.paste(fr, (x, y))
        d.text((x, y + CH - 20), ids[i], font=font, fill=(190, 210, 220))
    y2 = 28 + CH * 2 + 6
    d.text((10, y2), "同一套：无 / 轻装 / 重装（点部位按钮的反馈）", font=font, fill=(225, 232, 238))
    for i, (lbl, im) in enumerate([("无", outfit_overlay(base, [0]*n, 1.0)),
                                   ("轻装", outfit_overlay(base, [1]*n, 1.0)),
                                   ("重装", outfit_overlay(base, [2]*n, 1.0))]):
        fr = Image.fromarray(front(im).astype(np.uint8)).resize((CW - 8, 120), Image.LANCZOS)
        x = i * CW + 4
        sheet.paste(fr, (x, y2 + 24))
        d.text((x, y2 + 146), lbl, font=font, fill=(190, 210, 220))
    p = os.path.join(OUT, "换装验证.png")
    sheet.save(p)
    print("\n  验证通过，对照图:", p)


if __name__ == "__main__":
    main()
