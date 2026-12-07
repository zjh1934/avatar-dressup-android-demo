#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成「肤色 / 皮肤纹理」可控图层，让人体不只是一张固定脸。

产物：`assets/art/skin_layers.bin`（原样 PNG 字节，1024×1512）
  竖排 9 行，每行 1024×168，与 atlas 的头部 UV 带（y=0..168）对齐：
    行 0..5  6 档肤色（瓷白 / 浅肤 / 自然 / 小麦 / 深棕 / 深黑）
    行 6..8  3 档皮肤细节（光滑 / 自然 / 明显：毛孔 + 雀斑 + 细纹）
运行时按档位 get_rect 取对应行，直接 blend_rect 到合成贴图上，
零逐像素循环、Android 上不卡；细节层带羽化 mask，不会染到头发和背景。

用法: python3 tools/build_skin_variants.py
"""
import os, math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
import cv2

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "assets", "art", "skin_layers.bin")
PREVIEW = os.path.join(ROOT, "tools", "art_v2", "皮肤档位预览.png")

W, H, ROWS = 1024, 168, 9
RNG = np.random.default_rng(20261207)

# 6 档肤色（线性 sRGB 目标色），参考常见 Fitzpatrick 分型的简化教学档
TONES = [
    ("瓷白", (246, 226, 216)),
    ("浅肤", (238, 205, 184)),
    ("自然", (222, 182, 152)),
    ("小麦", (192, 143, 106)),
    ("深棕", (140, 96,  68)),
    ("深黑", (88,  60,  45)),
]
DETAILS = [("光滑", 0.0), ("自然", 0.14), ("明显", 0.30)]


def head_mask():
    """头部皮肤区域蒙版：脸 + 脖颈 + 耳，椭圆羽化，头发与背景不染。"""
    m = np.zeros((H, W), np.float32)
    # 脸：与妆容矩形 x=711..825 / y=12..158 对齐，稍外扩
    cv2.ellipse(m, ((768, 88), (78, 84), 0), 1.0, -1)
    # 脖颈
    cv2.rectangle(m, (740, 140, 796, 168), 1.0, -1)
    # 双耳
    cv2.ellipse(m, ((700, 92), (16, 26), 0), 0.8, -1)
    cv2.ellipse(m, ((836, 92), (16, 26), 0), 0.8, -1)
    m = cv2.GaussianBlur(m, (0, 0), 12)
    return np.clip(m, 0, 1)


def tone_row(rgb, mask):
    """肤色层：RGBA，皮肤区填目标肤色，alpha 由蒙版控制。
    用较低 alpha（0.30）叠在写实脸上，既改肤色又保留毛孔/明暗细节。"""
    a = np.zeros((H, W, 4), np.float32)
    a[..., 0] = rgb[0] / 255.0
    a[..., 1] = rgb[1] / 255.0
    a[..., 2] = rgb[2] / 255.0
    a[..., 3] = mask * 0.30
    return a


def detail_row(strength, mask):
    """皮肤细节层：毛孔（高频点）+ 雀斑（低频斑）+ 细纹（方向性），
    以灰度带 alpha 叠加，模拟皮肤纹理而非色块。"""
    if strength <= 0:
        return np.zeros((H, W, 4), np.float32)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    # 毛孔：高频随机点，低频包络调制密度
    pore = RNG.random((H, W)).astype(np.float32)
    pore = (pore > 0.86).astype(np.float32)
    pore = cv2.GaussianBlur(pore, (0, 0), 0.6)
    # 雀斑：低频噪声阈值
    freck = cv2.GaussianBlur(RNG.random((H, W)).astype(np.float32), (0, 0), 5.0)
    freck = np.clip((freck - 0.62) * 5.0, 0, 1)
    # 细纹：水平方向轻微条纹
    wrinkle = np.sin(yy * 0.9 + xx * 0.06) * 0.5 + 0.5
    wrinkle *= np.clip((yy - 40) / 80.0, 0, 1)
    detail = pore * 0.55 + freck * 0.75 + wrinkle * 0.10
    detail = np.clip(detail, 0, 1)
    # 暗斑：RGB 偏暗棕，alpha 由细节强度 × 蒙版控制
    a = np.zeros((H, W, 4), np.float32)
    a[..., 0] = 0.42
    a[..., 1] = 0.30
    a[..., 2] = 0.24
    a[..., 3] = detail * strength * mask * 1.6
    return np.clip(a, 0, 1)


def main():
    os.makedirs(os.path.dirname(PREVIEW), exist_ok=True)
    mask = head_mask()
    sheet = np.zeros((H * ROWS, W, 4), np.float32)
    for i, (name, rgb) in enumerate(TONES):
        sheet[i*H:(i+1)*H] = tone_row(rgb, mask)
        print(f"  tone[{i}] {name:4s} rgb={rgb}")
    for k, (name, s) in enumerate(DETAILS):
        sheet[(6+k)*H:(7+k)*H] = detail_row(s, mask)
        print(f"  detail[{k}] {name:4s} strength={s}")
    img = Image.fromarray(np.clip(sheet * 255, 0, 255).astype(np.uint8), "RGBA")
    img.save(OUT, "PNG", optimize=True)
    print("  写出", OUT, os.path.getsize(OUT), "bytes", img.size)

    # 预览：把每档叠到一张中性底脸上，直观看差别
    base = Image.new("RGB", (W, H), (218, 182, 156))
    bd = ImageDraw.Draw(base, "RGBA")
    bd.ellipse([690, 4, 846, 164], fill=(232, 200, 176, 255))
    bd.rectangle([740, 140, 796, 168], fill=(214, 174, 148, 255))
    base = base.filter(ImageFilter.GaussianBlur(6))
    prev = Image.new("RGB", (W // 2, (H // 2 + 24) * ROWS), (14, 16, 20))
    pd = ImageDraw.Draw(prev)
    for r in range(ROWS):
        layer = Image.fromarray(np.clip(sheet[r*H:(r+1)*H]*255,0,255).astype(np.uint8), "RGBA")
        comp = Image.alpha_composite(base.convert("RGBA"), layer).convert("RGB")
        comp = comp.resize((W//2, H//2), Image.LANCZOS)
        y = r * (H//2 + 24)
        prev.paste(comp, (0, y))
        label = (TONES[r][0] if r < 6 else DETAILS[r-6][0])
        pd.text((8, y + H//2 + 4), f"{'肤色' if r<6 else '纹理'} · {label}", fill=(225, 232, 238))
    prev.save(PREVIEW)
    print("  预览", PREVIEW)


if __name__ == "__main__":
    main()
