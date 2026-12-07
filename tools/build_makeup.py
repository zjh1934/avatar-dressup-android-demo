#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成 5 张带 alpha 的妆容贴图，供运行时按 HSB + UV 变换叠到脸部。

直接搬 huailiang/knead_proj 的 FaceMakeupShader.shader 设计：
  DEFINE_PART(1..5) 五个部位，每个部位有 _PartN_Tex / _PartN_Offset /
  _PartN_RotScale / _PartN_HSB；frag 里做 RGB→HSV、色相/饱和度/浓淡调整、
  LayerLinearLight 混合，最后写进 RenderTexture 再赋回材质。

本脚本只负责「画」这 5 张贴图（眉妆/眼影/瞳色/唇齿/面纹），
运行时在 Godot 里用 CPU Image 复刻同样的 HSV + LinearLight 合成。

输出 assets/config/makeup_*.bin（= RGBA PNG 原始字节，换扩展名以进 APK）
用法: python3 tools/build_makeup.py
"""
import os
import math
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "assets", "config")
RNG = np.random.default_rng(20261205)


def canvas(w, h):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    a = np.zeros((h, w, 4), dtype=np.float32)
    return a, xx, yy


def alpha_shape(w, h, fn):
    a, xx, yy = canvas(w, h)
    a[:, :, 3] = fn(xx, yy)
    return a


def brow(w=96, h=22):
    a, xx, yy = canvas(w, h)
    # 两道眉：左右各一条倾斜高斯带
    for cx in (w * 0.28, w * 0.72):
        t = (xx - cx) / (w * 0.19)
        y0 = h * 0.55 - t * h * 0.20
        band = np.exp(-((yy - y0) / (h * 0.26)) ** 2) * np.exp(-(t ** 2) * 1.4)
        a[:, :, 3] = np.maximum(a[:, :, 3], band * 0.92)
    a[:, :, 0:3] = [58, 40, 32]
    return a


def eyeshadow(w=96, h=20):
    a, xx, yy = canvas(w, h)
    for cx in (w * 0.28, w * 0.72):
        r = ((xx - cx) / (w * 0.21)) ** 2 + ((yy - h * 0.45) / (h * 0.42)) ** 2
        a[:, :, 3] = np.maximum(a[:, :, 3], np.clip(1 - r, 0, 1) ** 1.4 * 0.75)
    a[:, :, 0:3] = [92, 62, 108]
    return a


def iris(w=84, h=14):
    a, xx, yy = canvas(w, h)
    for cx in (w * 0.28, w * 0.72):
        r = np.sqrt(((xx - cx) / (h * 0.46)) ** 2 + ((yy - h * 0.5) / (h * 0.46)) ** 2)
        ring = np.clip(1 - abs(r - 0.72) * 3.2, 0, 1)
        a[:, :, 3] = np.maximum(a[:, :, 3], ring * 0.95)
        pupil = np.clip(1 - r * 2.4, 0, 1) * 0.7
        a[:, :, 3] = np.maximum(a[:, :, 3], pupil)
    a[:, :, 0:3] = [64, 96, 112]
    return a


def lip(w=48, h=14):
    a, xx, yy = canvas(w, h)
    t = (xx - w * 0.5) / (w * 0.5)
    upper = h * 0.44 - (1 - t * t) * h * 0.20
    lower = h * 0.56 + (1 - t * t) * h * 0.24
    m = np.exp(-((yy - upper) / (h * 0.20)) ** 2) + np.exp(-((yy - lower) / (h * 0.24)) ** 2)
    a[:, :, 3] = np.clip(m, 0, 1) * np.clip(1 - t * t, 0, 1) * 0.95
    a[:, :, 0:3] = [178, 74, 82]
    return a


def facial(w=114, h=146):
    a, xx, yy = canvas(w, h)
    # 面纹：颧骨淡淡的高光纹 + 鼻梁侧影，极淡
    for cx in (w * 0.24, w * 0.76):
        r = ((xx - cx) / (w * 0.20)) ** 2 + ((yy - h * 0.52) / (h * 0.26)) ** 2
        a[:, :, 3] = np.maximum(a[:, :, 3], np.clip(1 - r, 0, 1) ** 2 * 0.20)
    ridge = np.exp(-((xx - w * 0.5) / (w * 0.10)) ** 2) * 0.10
    a[:, :, 3] = np.maximum(a[:, :, 3], ridge)
    a[:, :, 0:3] = [206, 168, 150]
    return a


PARTS = {
    "makeup_brow": brow,
    "makeup_eyeshadow": eyeshadow,
    "makeup_iris": iris,
    "makeup_lip": lip,
    "makeup_facial": facial,
}


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, fn in PARTS.items():
        a = np.clip(fn() * 255, 0, 255).astype(np.uint8)
        # 加一点纤维颗粒，避免纯色塑料感
        gr = RNG.normal(0, 3, a.shape[:2]).astype(np.float32)
        a[:, :, 0:3] = np.clip(a[:, :, 0:3].astype(np.float32) + gr[..., None], 0, 255).astype(np.uint8)
        im = Image.fromarray(a, "RGBA")
        import io
        buf = io.BytesIO()
        im.save(buf, format="PNG", optimize=True)
        raw = buf.getvalue()
        bin_path = os.path.join(OUT, name + ".bin")
        png_path = os.path.join(OUT, name + ".png")
        open(bin_path, "wb").write(raw)
        open(png_path, "wb").write(raw)
        print("  %-26s %6d B  %s" % (os.path.basename(bin_path), len(raw), im.size))
    print("完成 5 张妆容贴图（眉 / 眼影 / 瞳色 / 唇齿 / 面纹）")


if __name__ == "__main__":
    main()
