#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把生图素材 + 代码画图落成游戏世界贴图，替掉「体块 + 纯色」的我的世界观感。

来源分工
  * 生图 tools/art_source/city_dusk.jpg  -> 远景城市天际线（写实街景，去水印）
  * 生图 tools/art_source/facade.jpg     -> 红砖立面 + 玻璃幕墙立面（裁切去水印）
  * 代码画图                             -> 柏油路面 / 人行道混凝土（颗粒、裂纹、湿反光）

输出 assets/world/{city_backdrop,brick_wall,glass_facade,asphalt,sidewalk}.jpg
用法: python3 tools/build_world_art.py
"""
import os
import math
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(HERE, "art_source")
OUT = os.path.join(ROOT, "assets", "world")
RNG = np.random.default_rng(20261205)


def jpg(im, name, q=88):
    p = os.path.join(OUT, name)
    im.convert("RGB").save(p, "JPEG", quality=q, optimize=True, progressive=True)
    print("  %-26s %8d B  %s" % (name, os.path.getsize(p), im.size))


def vignette(im, strength=0.55):
    """四角压暗，顺带把右下角 AI 生成水印压到看不见。"""
    a = np.asarray(im.convert("RGB"), dtype=np.float32)
    h, w = a.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    nx = (xx / w - 0.5) * 2
    ny = (yy / h - 0.5) * 2
    r = np.sqrt(nx * nx + ny * ny) / 1.414
    f = 1.0 - strength * np.clip(r, 0, 1) ** 2.2
    # 右下角水印区额外压暗
    wm = np.clip((nx - 0.45) * 3, 0, 1) * np.clip((ny - 0.62) * 3, 0, 1)
    f = f * (1 - 0.78 * wm)
    return Image.fromarray(np.clip(a * f[..., None], 0, 255).astype(np.uint8), "RGB")


def noise(h, w, scale, amp, seed=0):
    rng = np.random.default_rng(9000 + seed)
    gh, gw = max(2, h // scale), max(2, w // scale)
    a = rng.random((gh, gw)).astype(np.float32)
    im = Image.fromarray((a * 255).astype(np.uint8)).resize((w, h), Image.BILINEAR)
    return (np.asarray(im, dtype=np.float32) / 255.0 - 0.5) * amp


def asphalt_texture():
    """写实柏油：骨料颗粒 + 细裂纹 + 潮湿反光斑。"""
    h = w = 1024
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    img = np.zeros((h, w, 3), np.float32) + np.array([46, 48, 52], np.float32)
    img += noise(h, w, 3, 26, 1)[..., None]        # 骨料颗粒
    img += noise(h, w, 11, 12, 2)[..., None]       # 中频色差
    img += noise(h, w, 64, 16, 3)[..., None]       # 大块沥青深浅
    img += RNG.normal(0, 2.6, (h, w, 1)).astype(np.float32)
    # 细裂纹（低频脊线取阈值）
    crack = np.abs(np.sin(xx * 0.021 + np.sin(yy * 0.013) * 2.4) * np.cos(yy * 0.017))
    img -= (np.clip((crack - 0.86) * 10, 0, 1) * 26)[..., None]
    # 湿润反光斑（低频亮斑）
    wet = np.clip(np.sin(xx * 0.009 + 1.3) * np.cos(yy * 0.011 - 0.6), 0, 1) ** 3
    img += (wet * 22)[..., None] * np.array([1.0, 0.82, 0.68])
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")


def sidewalk_texture():
    """人行道混凝土：板缝 + 水磨石骨料 + 磨损。"""
    h = w = 1024
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    img = np.zeros((h, w, 3), np.float32) + np.array([132, 128, 120], np.float32)
    img += noise(h, w, 4, 22, 5)[..., None]
    img += noise(h, w, 24, 12, 6)[..., None]
    img += RNG.normal(0, 2.2, (h, w, 1)).astype(np.float32)
    # 板缝：每 256px 一条横缝、每 512px 一条纵缝
    gx = np.minimum(np.mod(xx, 512), 512 - np.mod(xx, 512))
    gy = np.minimum(np.mod(yy, 256), 256 - np.mod(yy, 256))
    seam = np.clip(6 - np.minimum(gx, gy), 0, 6) / 6
    img -= (seam * 42)[..., None]
    # 边缘磨损
    img += (np.sin(xx * 0.05) * np.sin(yy * 0.05) * 3)[..., None]
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")


def main():
    os.makedirs(OUT, exist_ok=True)

    # 1) 远景城市：裁掉底部水印带 + 四角压暗
    city = Image.open(os.path.join(SRC, "city_dusk.jpg")).convert("RGB")
    city = city.crop((0, 0, city.width, int(city.height * 0.94)))
    city = vignette(city, 0.42)
    jpg(city, "city_backdrop.jpg", 90)

    # 2) 建筑立面：左 2/3 红砖，右 1/3 玻璃幕墙（镜像拼成可平铺方图）
    fac = Image.open(os.path.join(SRC, "facade.jpg")).convert("RGB")
    fw, fh = fac.size
    fac = fac.crop((0, 0, fw, int(fh * 0.93)))     # 去底部水印
    fw, fh = fac.size
    brick = fac.crop((0, 0, int(fw * 0.68), fh))
    jpg(brick.resize((768, 1024), Image.LANCZOS), "brick_wall.jpg", 90)

    gl = fac.crop((int(fw * 0.68), 0, fw, fh)).resize((512, 1024), Image.LANCZOS)
    gl2 = gl.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    glass = Image.new("RGB", (1024, 1024))
    glass.paste(gl, (0, 0)); glass.paste(gl2, (512, 0))
    jpg(vignette(glass, 0.18), "glass_facade.jpg", 90)

    # 3) 纯代码画的路面
    jpg(asphalt_texture(), "asphalt.jpg", 88)
    jpg(sidewalk_texture(), "sidewalk.jpg", 88)
    print("世界贴图完成：生图 3 张 + 代码画 2 张")


if __name__ == "__main__":
    main()
