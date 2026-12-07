#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成「贴身写实服装 atlas」：贴在真人网格的圆柱 UV 上，取代方块装备。

为什么要这样改
--------------
上一版把上衣做成 BoxMesh、帽子做成 CylinderMesh、鞋做成 BoxMesh 扣在人体外面，
人就被盖成一个红色方盒子 —— 那不是换装，是「我的世界」。
这一版衣服 = 真人网格表面本身的贴图：人体曲线、34 个 morph 顶点捏脸、
23 骨骼蒙皮动画全部保留，换装只是换一张 atlas。这也是 Unity/UE 里
「共享骨架 + 材质换装」最轻量、最不会穿模的做法。

UV 约定（见 tools/build_human_glb.py 的 cylinder_uv）
    u = 0.5 + atan2(z, x) / 2π     正面(+Z)=0.75  背面(-Z)=0.25  右侧=0.5  左侧=0/1
    v = 1 - y / 1.75               头顶=0  脚底=1（图片左上为原点，与 glTF 一致）

美术来源（用户指定的两条路）
    * 生图：tools/art_source/char_male_real.jpg / char_female_real.jpg 裁出写实人脸
    * 代码画图：布料织纹、褶皱、领口门襟纽扣、裤缝、皮革鞋、头发、配件全部用 numpy/PIL 画
    * 配色与配件状态来自 assets/cards/cards.json（同一份 PNG 卡数据）

输出 assets/art/atlas_<id>.png × 8，另存 preview_atlas.png 供人工检查。
用法: python3 tools/build_atlas.py
"""
import json
import os
import math
import shutil

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(HERE, "art_source")
OUT = os.path.join(ROOT, "tools", "art_output")
BIN_OUT = os.path.join(ROOT, "assets", "art")
CARDS = os.path.join(ROOT, "assets", "cards", "cards.json")

W = H = 1024
RNG = np.random.default_rng(20261205)


# ---------------------------------------------------------------- 基础绘制工具
def noise(h, w, scale, amp, seed=0):
    rng = np.random.default_rng(20261205 + seed)
    gh, gw = max(2, h // scale), max(2, w // scale)
    a = rng.random((gh, gw)).astype(np.float32)
    im = Image.fromarray((a * 255).astype(np.uint8)).resize((w, h), Image.BILINEAR)
    return (np.asarray(im, dtype=np.float32) / 255.0 - 0.5) * amp


def fabric(h, w, base, kind="twill", seed=0):
    """写实布料：织纹 + 低频褶皱 + 颗粒 + 轻微色差。"""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    img = np.zeros((h, w, 3), dtype=np.float32) + np.asarray(base, dtype=np.float32)

    if kind == "knit":            # 针织：纵向罗纹 + 横向线圈
        rib = np.sin(xx * 0.62) * 6.0 + np.sin(xx * 2.4) * 2.0
        loop = np.sin(yy * 1.15 + np.sin(xx * 0.31) * 1.6) * 3.0
        img += (rib + loop)[..., None]
    elif kind == "leather":       # 皮革：不规则裂纹 + 大块高光
        crack = np.sin(xx * 0.09 + np.sin(yy * 0.031) * 2.2) * np.cos(yy * 0.07)
        img += (crack * 4.0)[..., None]
        img += (np.sin(yy * 0.012) * 7.0)[..., None]
    elif kind == "denim":         # 牛仔：斜纹
        img += (np.sin((xx + yy) * 0.55) * 3.2)[..., None]
        img += (np.sin((xx - yy * 0.3) * 0.18) * 2.0)[..., None]
    elif kind == "wool":          # 呢料：粗颗粒
        img += noise(h, w, 4, 13, seed)[..., None]
        img += (np.sin(xx * 0.25) * np.sin(yy * 0.22) * 2.5)[..., None]
    else:                          # twill 风衣斜纹
        img += (np.sin((xx * 0.7 + yy * 0.35)) * 2.6)[..., None]
        img += (np.sin(xx * 0.16) * 1.8)[..., None]

    # 垂直褶皱（衣料自然垂坠的明暗）
    fold = np.sin(xx * 0.024 + np.sin(yy * 0.006) * 1.4) * 9.0
    fold += np.sin(xx * 0.055 + 1.2) * 4.0
    img -= fold[..., None]
    # 颗粒 / 纤维
    img += noise(h, w, 2, 6, seed + 1)[..., None]
    img += RNG.normal(0, 1.4, (h, w, 1)).astype(np.float32)
    return np.clip(img, 0, 255).astype(np.uint8)


def skin(h, w, base=(222, 178, 150), seed=3):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    img = np.zeros((h, w, 3), dtype=np.float32) + np.asarray(base, dtype=np.float32)
    img += noise(h, w, 22, 16, seed)[..., None]      # 低频色斑
    img += noise(h, w, 5, 7, seed + 1)[..., None]    # 毛孔
    img += RNG.normal(0, 2.0, (h, w, 1)).astype(np.float32)
    img += (np.sin(xx * 0.03) * 3)[..., None]
    return np.clip(img, 0, 255).astype(np.uint8)


def rect(img, x0, y0, x1, y1, color, alpha=1.0):
    """带透明度的矩形叠加。"""
    x0, y0, x1, y1 = [int(v) for v in (x0, y0, x1, y1)]
    x0, x1 = max(0, x0), min(W, x1)
    y0, y1 = max(0, y0), min(H, y1)
    if x1 <= x0 or y1 <= y0:
        return
    sub = img[y0:y1, x0:x1].astype(np.float32)
    c = np.asarray(color, dtype=np.float32)
    img[y0:y1, x0:x1] = (sub * (1 - alpha) + c * alpha).astype(np.uint8)


def disc(img, cx, cy, r, color, alpha=1.0):
    yy, xx = np.mgrid[0:H, 0:W]
    m = ((xx - cx) ** 2 + (yy - cy) ** 2) <= r * r
    sub = img[m].astype(np.float32)
    img[m] = (sub * (1 - alpha) + np.asarray(color, np.float32) * alpha).astype(np.uint8)


def paste_face(img, src_path, box):
    """把 AI 生成的写实人脸裁出来，贴到 atlas 的正面头部区。"""
    if not os.path.exists(src_path):
        return False
    im = Image.open(src_path).convert("RGB")
    iw, ih = im.size
    # 生成图为 3:4 全身立绘，头部大致在上方中央 34% 宽、24% 高
    crop = im.crop((int(iw * 0.30), int(ih * 0.012), int(iw * 0.70), int(ih * 0.255)))
    x0, y0, x1, y1 = box
    crop = crop.resize((x1 - x0, y1 - y0), Image.LANCZOS)
    img[y0:y1, x0:x1] = np.asarray(crop, dtype=np.uint8)
    # 边缘柔化，避免和侧脸肤色硬接缝
    edge = 10
    for k in range(edge):
        a = k / edge
        img[y0:y1, x0 + k, :] = (img[y0:y1, x0 + k, :] * (1 - a) + 216 * a).astype(np.uint8)
        img[y0:y1, x1 - 1 - k, :] = (img[y0:y1, x1 - 1 - k, :] * (1 - a) + 216 * a).astype(np.uint8)
    return True


def col(rgb):
    a = rgb if isinstance(rgb, (list, tuple)) else [232, 186, 156]
    return tuple(int(v) for v in a[:3])


def shade(c, f):
    return tuple(max(0, min(255, int(v * f))) for v in c)


# ---------------------------------------------------------------- 单张 atlas
def build_atlas(card, face_src, kind_override=None):
    top = col(card.get("top", [62, 66, 72]))
    bottom = col(card.get("bottom", [44, 46, 50]))
    shoes = col(card.get("shoes", [30, 28, 28]))
    skin_rgb = col(card.get("skin", [232, 186, 156]))
    hair_rgb = shade(col(card.get("hair", [38, 29, 25])), 1.0)
    gloss = float(card.get("gloss", 0.35))
    slots = card.get("slots", [1, 0, 1, 1, 1, 0, 0, 0, 0, 0])
    # v0.7.0：14 槽（Frever 衣柜分类），按 key 取值而不是旧 10 槽下标
    schema = json.load(open(os.path.join(ROOT, "assets", "config", "avatar_schema.json"), encoding="utf-8"))
    slot_keys = [str(s["k"]) for s in schema["wardrobe_slots"]]
    S = {k: (int(slots[i]) if i < len(slots) else 0) for i, k in enumerate(slot_keys)}
    def sv(k):
        return int(S.get(k, 0))
    name = str(card.get("name", ""))

    # 布料种类按卡名/光泽挑
    if "皮革" in name or "夜行" in name or gloss > 0.7:
        fk = "leather"
    elif "针织" in name or "奶油" in name or "卫衣" in name:
        fk = "knit"
    elif "牛仔" in name or "户外" in name:
        fk = "denim"
    elif "大衣" in name or "暖冬" in name:
        fk = "wool"
    else:
        fk = "twill"
    if kind_override:
        fk = kind_override

    # 1) 全幅先铺皮肤，再按 v 带覆盖衣服
    img = skin(H, W, skin_rgb, seed=5)
    HEAD_END = int(H * 0.165)      # y≈1.46
    TORSO_END = int(H * 0.44)      # y≈0.98
    SHOE_START = int(H * 0.935)    # y≈0.11

    # 上衣（躯干 + 手臂）：u 整圈都是布料
    cloth = fabric(TORSO_END - HEAD_END, W, top, fk, seed=11)
    img[HEAD_END:TORSO_END] = cloth

    # 下装
    pants = fabric(SHOE_START - TORSO_END, W, bottom, "denim" if fk != "leather" else "leather", seed=21)
    img[TORSO_END:SHOE_START] = pants

    # 鞋：深色皮革 + 鞋面高光
    shoe = fabric(H - SHOE_START, W, shoes, "leather", seed=31)
    img[SHOE_START:H] = shoe
    for yy in range(SHOE_START, H, 9):
        rect(img, 0, yy, W, yy + 1, shade(shoes, 1.45), 0.35)

    # 头部：头发（侧后方）+ 正面写实人脸
    head = skin(HEAD_END, W, hair_rgb, seed=7)
    img[0:HEAD_END] = head
    # 鬓角/后脑发丝纹理
    for xx in range(0, W, 3):
        rect(img, xx, 0, xx + 1, HEAD_END, shade(hair_rgb, 0.72 if xx % 2 else 1.12), 0.25)
    FACE = (int(W * 0.695), int(H * 0.012), int(W * 0.805), int(H * 0.155))
    if not paste_face(img, face_src, FACE):
        # 没生图时退化成代码画的脸
        rect(img, *FACE, skin_rgb)
    # 脖子阴影
    rect(img, int(W * 0.70), int(H * 0.148), int(W * 0.80), int(H * 0.172), shade(skin_rgb, 0.72), 0.8)

    # 2) 服装结构：领口 / 门襟 / 纽扣 / 口袋 / 裤缝（正面 u≈0.75 = px 768）
    FX = int(W * 0.75)
    # 领口 V
    for k in range(26):
        half = int(6 + k * 2.6)
        y = HEAD_END + k
        rect(img, FX - half, y, FX - half + 3, y + 1, shade(top, 0.45), 0.85)
        rect(img, FX + half - 3, y, FX + half, y + 1, shade(top, 0.45), 0.85)
    rect(img, FX - 4, HEAD_END + 24, FX + 4, TORSO_END, shade(top, 0.62), 0.9)  # 门襟
    for i in range(7):
        cy = HEAD_END + 55 + i * int((TORSO_END - HEAD_END - 70) / 7)
        disc(img, FX, cy, 4, shade(top, 1.7 if gloss > 0.5 else 1.25), 0.9)
    # 胸前口袋
    for sx in (-1, 1):
        px = FX + sx * 150
        rect(img, px - 62, HEAD_END + 90, px + 62, HEAD_END + 155, shade(top, 0.82), 0.45)
        rect(img, px - 62, HEAD_END + 90, px + 62, HEAD_END + 94, shade(top, 0.55), 0.8)
    # 袖口（左右两侧 u≈0.5 / 1.0）
    for ux in (0.5, 0.0, 1.0):
        cx = int(W * ux) % W
        rect(img, max(0, cx - 34), int(H * 0.30), min(W, cx + 34), int(H * 0.315), shade(top, 0.6), 0.7)
    # 裤中缝（正面与背面）
    for ux in (0.75, 0.25):
        cx = int(W * ux)
        rect(img, cx - 2, TORSO_END, cx + 2, SHOE_START, shade(bottom, 0.7), 0.55)
    # 腰线
    rect(img, 0, TORSO_END - 4, W, TORSO_END + 3, shade(bottom, 0.62), 0.7)

    # 3) 按 10 部位槽位叠加配件（数据来自 PNG 卡）
    #    haircut / headwear / glasses / makeup / jacket / outfit / pants / skirt / socks /
    #    shoes / accessory / jewelry / gloves / bodyface（Frever 14 类）
    if sv('headwear') > 0:   # 帽饰：帽顶 + 帽檐
        hy = int(H * 0.018)
        rect(img, int(W * 0.66), hy, int(W * 0.84), hy + 44, shade(top, 0.55), 0.92)
        rect(img, int(W * 0.62), hy + 38, int(W * 0.88), hy + 50, shade(top, 0.42), 0.95)
        if sv('headwear') == 2:
            rect(img, int(W * 0.62), hy + 50, int(W * 0.88), int(H * 0.10), shade(top, 0.5), 0.75)
    if sv('glasses') > 0:   # 眼镜：两片镜框 + 鼻梁
        gy = int(H * 0.072)
        for gx in (int(W * 0.722), int(W * 0.778)):
            rect(img, gx - 16, gy, gx + 16, gy + 13, (26, 28, 32), 0.85)
            rect(img, gx - 13, gy + 2, gx + 13, gy + 11, (120, 150, 170), 0.35)
        rect(img, int(W * 0.738), gy + 5, int(W * 0.762), gy + 8, (26, 28, 32), 0.9)
    if sv('jewelry') > 0 or sv('accessory') > 0:   # 首饰 / 配饰：领口吊坠
        disc(img, FX, HEAD_END + 40, 7, (196, 164, 96), 0.95)
    if sv('outfit') > 0 or sv('jacket') > 0:   # 外套 / 连体衣：背面（u≈0.25）覆盖躯干
        cx = int(W * 0.25)
        rect(img, cx - 165, HEAD_END + 10, cx + 165, int(H * 0.60), shade(bottom, 0.88 if sv('outfit') == 1 else 0.7), 0.9)
        rect(img, cx - 165, HEAD_END + 10, cx - 158, int(H * 0.60), shade(bottom, 0.5), 0.8)
        rect(img, cx + 158, HEAD_END + 10, cx + 165, int(H * 0.60), shade(bottom, 0.5), 0.8)
    if sv('gloves') > 0:   # 手套：两侧手部区
        for ux in (0.5, 1.0):
            cx = int(W * ux) % W
            rect(img, max(0, cx - 40), int(H * 0.315), min(W, cx + 40), int(H * 0.36), shade(top, 0.7), 0.9)
    if sv('bodyface') > 0:   # 体妆：右侧细长纹样
        cx = int(W * 0.5)
        rect(img, cx - 7, int(H * 0.33), cx + 7, int(H * 0.62), shade(shoes, 1.2), 0.85)

    # 4) 全局光照：正面偏亮、侧面偏暗，模拟圆柱体积
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    u = xx / W
    lit = 0.82 + 0.22 * np.cos((u - 0.75) * 2 * math.pi)   # 正面(u=.75)最亮
    lit = np.clip(lit, 0.62, 1.04)
    img = np.clip(img.astype(np.float32) * lit[..., None], 0, 255).astype(np.uint8)

    return Image.fromarray(img, "RGB")


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(BIN_OUT, exist_ok=True)
    cfg = json.load(open(CARDS, encoding="utf-8"))
    cards = cfg["cards"]
    male = os.path.join(SRC, "char_male_real.jpg")
    female = os.path.join(SRC, "char_female_real.jpg")

    made = []
    for c in cards:
        is_female = "女" in str(c.get("name", "")) or c.get("id") == "char_alt"
        src = female if is_female else male
        im = build_atlas(c, src)
        p = os.path.join(OUT, "atlas_" + str(c["id"]) + ".png")
        im.save(p, "PNG", optimize=True)
        # 同时写一份 .bin（同样的 PNG 字节，只换扩展名）：
        # Godot 会把 *.png 导入成 .ctex 并把原文件丢掉，Android 上就读不到原始字节；
        # *.bin 是未导入的普通文件，include_filter 能把它原样打进 APK。
        shutil.copyfile(p, os.path.join(BIN_OUT, "atlas_" + str(c["id"]) + ".bin"))
        made.append((p, c))
        print("  %-30s %7d B  %-8s  top=%s" % (
            os.path.basename(p), os.path.getsize(p),
            "女" if is_female else "男", c.get("top")))

    # 拼一张预览图，方便人工检查 8 张 atlas
    cols, rows = 4, 2
    tw, th = 256, 256
    sheet = Image.new("RGB", (cols * tw, rows * th), (18, 20, 24))
    for i, (p, _) in enumerate(made):
        t = Image.open(p).resize((tw, th), Image.LANCZOS)
        sheet.paste(t, ((i % cols) * tw, (i // cols) * th))
    sheet.save(os.path.join(OUT, "preview_atlas.png"), "PNG", optimize=True)
    print("  预览:", os.path.join(OUT, "preview_atlas.png"))
    print("完成 %d 张贴身写实服装 atlas" % len(made))


if __name__ == "__main__":
    main()
