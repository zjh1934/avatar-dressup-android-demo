#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""v0.8.0 美术打磨管线：把「缝合怪」换成统一视觉语言。

三个来源，全部自己看过效果：
  A. 生图工具：9 张同 seed 体系的写实角色定妆照 + 1 张黄昏城市背景板
     （/data/workspace/art_new/*.png，统一冷蓝环境光 + 暖橙侧逆光）
  B. 网上 CC0：zuujis-cc0/polyhaven-textures-* 镜像（Poly Haven 原始资源 CC0，
     可商用免署名），从 raw.githubusercontent / jsDelivr 下载 27 张 1K PBR 贴图
     （/data/workspace/art_new/cc0/*.jpg）
  C. 代码画：领口/门襟/纽扣/口袋/裤缝/袖口/腰带结构线、光照渐变、
     胶片颗粒、统一 LUT、边缘羽化融合

产物：
  tools/art_v2/atlas_*.png        8 张贴身服装 atlas（实拍纹理，不再是色块）
  tools/art_v2/card_*.jpg         8 张统一风格卡面底图
  assets/art/atlas_*.bin          进 APK 的原样字节
  assets/world/*.jpg              城市背景板 + CC0 地面/立面
  tools/art_v2/preview_atlas.png  自查拼版
  tools/art_v2/preview_world.png  世界贴图自查拼版

用法: python3 tools/build_art_v2.py
"""
import os, io, math
import numpy as np
import cv2
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = "/data/workspace/art_new"
CC0 = os.path.join(SRC, "cc0")
OUT = os.path.join(HERE, "art_v2")
os.makedirs(OUT, exist_ok=True)

RNG = np.random.default_rng(20261207)

# 8 张卡 ↔ 定妆照 ↔ CC0 布料 ↔ 主色
# (卡片 id, 定妆照, CC0 布料, 上衣主色, 下装主色, 鞋色, 款式, 中文名)
SETS = [
    ("char_male",     "male",             "denim_fabric",       (68, 104, 148),(42, 52, 68),(28, 30, 34), "denim",   "都市·男"),
    ("char_alt",      "character_master", "caban",              (226, 214, 192),(52, 58, 66),(28, 30, 34),"blazer",  "都市·女"),
    ("coord_trench",  "trench",           "caban",              (132, 150, 176),  (38, 42, 48), (20, 22, 26), "blazer",  "炭灰风衣"),
    ("coord_hoodie",  "hoodie",           "cotton_jersey",      (184, 72, 52), (62, 66, 72), (228, 226, 220),"hoodie","周末卫衣"),
    ("coord_field",   "field",            "caban",              (76, 107, 74), (150, 136, 104),(58, 44, 34),"field",  "户外夹克"),
    ("coord_leather", "leather",          "floral_jacquard",    (24, 26, 30),  (24, 26, 30), (18, 18, 20), "leather", "夜行黑"),
    ("coord_knit",    "knit",             "curly_teddy_natural",(230, 214, 189),(168, 168, 162),(232, 226, 214),"knit","奶油针织"),
    ("coord_coat",    "coat",             "crepe_satin",        (214, 92, 72), (34, 34, 38), (22, 20, 22), "coat",    "暖冬大衣"),
]

# ------------------------------------------------------------------ 通用工具
def load_rgb(path):
    return Image.open(path).convert("RGB")

def to_np(im):
    return np.asarray(im).astype(np.float32) / 255.0

def to_pil(a):
    return Image.fromarray(np.clip(a * 255, 0, 255).astype(np.uint8), "RGB")

def remove_watermark(im):
    """生成图右下角的白色角标：inpaint 掉，周边是暗色地面，补完看不出来。"""
    a = np.asarray(im).copy()
    h, w = a.shape[:2]
    x0, y0 = int(w * 0.845), int(h * 0.905)
    mask = np.zeros((h, w), np.uint8)
    mask[y0:int(h * 0.985), x0:int(w * 0.995)] = 255
    out = cv2.inpaint(cv2.cvtColor(a, cv2.COLOR_RGB2BGR), mask, 7, cv2.INPAINT_TELEA)
    return Image.fromarray(cv2.cvtColor(out, cv2.COLOR_BGR2RGB), "RGB")

def lut(im, cold=0.10, warm=0.07, desat=0.88, grain=0.012):
    """统一视觉语言：暗部偏冷蓝、亮部偏暖橙、降饱和、细胶片颗粒。
    所有照片 / CC0 贴图 / 代码画结构线都过这一层，消除拼贴感。"""
    a = to_np(im)
    lum = a @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    lum = lum[..., None]
    # 暗部冷、亮部暖
    c = np.array([1 - cold, 1 - cold * 0.35, 1 + cold * 0.8], np.float32)
    w = np.array([1 + warm, 1 + warm * 0.25, 1 - warm * 0.7], np.float32)
    t = np.clip(lum * 1.6, 0, 1)
    mul = c * (1 - t) + w * t
    a = a * mul
    # 降饱和
    g = a @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    a = g[..., None] * (1 - desat) + a * desat
    # 颗粒
    n = RNG.normal(0, grain, a.shape[:2]).astype(np.float32)[..., None]
    a = np.clip(a + n, 0, 1)
    return to_pil(a)

def soft_light(base, detail, amount=0.35):
    """把 CC0 织纹叠到实拍衣服上：soft light，保留照片光影又补回高频细节。"""
    b, d = to_np(base), to_np(detail)
    out = np.where(d < 0.5,
                   b - (1 - 2 * d) * b * (1 - b),
                   b + (2 * d - 1) * (np.sqrt(np.clip(b, 0, 1)) - b))
    return to_pil(b * (1 - amount) + out * amount)

def feather_mask(w, h, x0, x1, y0, y1, feather=42):
    """矩形羽化遮罩，用来把照片纹理融进布料底，避免硬边（旧版最丑的地方）。"""
    m = np.zeros((h, w), np.float32)
    m[y0:y1, x0:x1] = 1.0
    m = cv2.GaussianBlur(m, (0, 0), feather)
    return m[..., None]

def blend(base, top, mask):
    return to_pil(to_np(base) * (1 - mask) + to_np(top) * mask)

def tint(im, rgb, amount=0.30):
    a = to_np(im)
    c = np.array(rgb, np.float32) / 255.0
    lum = (a @ np.array([0.2126, 0.7152, 0.0722], np.float32))[..., None]
    return to_pil(a * (1 - amount) + (lum * c * 1.35) * amount)

# ------------------------------------------------------------------ 抠图
_person_cache = {}

def person_mask(im):
    """grabCut 抠出人物；9 张照片同一构图、背景暗、人物暖光打亮，效果稳定。"""
    key = id(im)
    if key in _person_cache:
        return _person_cache[key]
    a = np.asarray(im)
    h, w = a.shape[:2]
    bgd = np.zeros((1, 65), np.float64)
    fgd = np.zeros((1, 65), np.float64)
    mask = np.zeros(a.shape[:2], np.uint8)
    rect = (int(w * 0.24), int(h * 0.015), int(w * 0.52), int(h * 0.975))
    cv2.grabCut(cv2.cvtColor(a, cv2.COLOR_RGB2BGR), mask, rect, bgd, fgd, 6, cv2.GC_INIT_WITH_RECT)
    m = np.where((mask == 1) | (mask == 3), 255, 0).astype(np.uint8)
    m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8))
    # 膨胀：边缘完全不透明，避免半透明处透出照片里的暗背景（头顶黑晕的来源）
    # 只保留最大连通域（人物主体），剔除手臂旁被误判成前景的孤立暗块
    n, lab, stats, _ = cv2.connectedComponentsWithStats(m, 8)
    if n > 1:
        main = 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
        m = np.where(lab == main, 255, 0).astype(np.uint8)
    # 填内部孔洞
    inv = cv2.bitwise_not(m)
    ff = inv.copy()
    flood = np.zeros((h + 2, w + 2), np.uint8)
    cv2.floodFill(ff, flood, (0, 0), 255)
    holes = cv2.bitwise_not(ff)
    m = cv2.bitwise_or(m, holes)
    m = cv2.dilate(m, np.ones((3, 3), np.uint8), iterations=1)
    m = cv2.GaussianBlur(m, (0, 0), 4.0).astype(np.float32) / 255.0
    _person_cache[key] = m
    return m

def photo_strip(im, y0, y1, x0=0.26, x1=0.74, out_w=1024, out_h=286, use_mask=True):
    """从定妆照裁一条人体带，横向展开成圆柱 UV 的一段。

    圆柱一圈用「正面 + 镜像正面」拼，避免直接拉伸把衣服拉糊；
    再用羽化跟 CC0 布料底融合。"""
    a = np.asarray(im)
    h, w = a.shape[:2]
    crop = a[int(h * y0):int(h * y1), int(w * x0):int(w * x1)]
    m = None
    if use_mask:
        mm = person_mask(im)[int(h * y0):int(h * y1), int(w * x0):int(w * x1)]
        m = Image.fromarray((np.clip(mm, 0, 1) * 255).astype(np.uint8)).resize(
            crop.shape[:2][::-1], Image.LANCZOS)
    src = Image.fromarray(crop, "RGB")
    # 正面直接展开；镜像会造出「两个头 / 对称接缝」，v2.1 起禁用
    strip = src.resize((out_w, out_h), Image.LANCZOS)
    return strip, m

def fabric_base(name, w, h, rgb):
    """CC0 布料 albedo 平铺 + 染色；没有该材质时退回代码画织纹。"""
    p = os.path.join(CC0, f"textile_{name}_diff.jpg")
    if os.path.exists(p):
        t = Image.open(p).convert("RGB")
        # 平铺到目标尺寸
        tw, th = t.size
        canvas = Image.new("RGB", (w, h))
        for yy in range(0, h, th):
            for xx in range(0, w, tw):
                canvas.paste(t, (xx, yy))
        return tint(lut(canvas), rgb, 0.46)
    # 代码画兜底：斜纹 + 噪声
    yy, xx = np.mgrid[0:h, 0:w]
    twill = np.sin((xx * 0.16 + yy * 0.09)) * 0.5 + 0.5
    noise = RNG.normal(0, 0.035, (h, w))
    v = np.clip(0.7 + twill * 0.12 + noise, 0, 1)
    c = np.array(rgb, np.float32) / 255.0
    return to_pil(v[..., None] * c)

# ------------------------------------------------------------------ 结构线（代码画）
def draw_garment(img, style, rgb):
    """轻量结构线：只画局部细节（门襟/纽扣/口袋/裤缝/褶皱），
    不画横贯整幅的色带——那正是旧版「缝合怪」最刺眼的地方。"""
    overlay = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay, "RGBA")
    W, H = img.size
    cx = W // 2
    soft = (10, 13, 18, 70)
    hi = (225, 218, 200, 48)
    btn = (18, 20, 24, 150)

    # 领口 V（细，不横贯）
    d.line([(cx - 92, 172), (cx - 44, 196), (cx, 226),
            (cx + 44, 196), (cx + 92, 172)], fill=soft, width=4, joint="curve")
    # 门襟
    d.line([(cx, 228), (cx, 442)], fill=soft, width=3)
    d.line([(cx + 2, 230), (cx + 2, 440)], fill=hi, width=1)
    # 纽扣
    for i in range(4):
        by = 256 + i * 52
        d.ellipse([cx - 5, by - 5, cx + 5, by + 5], fill=btn,
                  outline=(160, 152, 134, 90), width=1)
    # 口袋（小、带盖）
    for px in (cx - 190, cx + 130):
        d.rounded_rectangle([px, 300, px + 62, 338], radius=6,
                            fill=(12, 15, 20, 45), outline=soft, width=2)
    # 裤缝
    d.line([(cx, 470), (cx, 946)], fill=soft, width=3)
    d.line([(cx + 2, 470), (cx + 2, 946)], fill=hi, width=1)
    for lx in (cx - 210, cx + 210):
        d.line([(lx, 480), (lx - 8, 938)], fill=soft, width=2)
    overlay = overlay.filter(ImageFilter.GaussianBlur(0.8))
    return Image.alpha_composite(img.convert("RGBA"), overlay).convert("RGB")


# ------------------------------------------------------------------ 单张 atlas
def _photo_band(a, y0, y1, w, h):
    """从定妆照裁一条 y 带，横向放大铺满 w；保留照片里的布料光影与褶皱。"""
    ph, pw = a.shape[:2]
    crop = a[int(ph * y0):int(ph * y1), :]
    return lut(Image.fromarray(crop, "RGB").resize((w, h), Image.LANCZOS))


def dye_soft(img, rgb, amount=0.55):
    """soft-light 染色：改色相但保留照片明暗与布料褶皱，比直接 tint 更不容易洗成色片。"""
    solid = Image.new("RGB", img.size, tuple(int(v) for v in rgb))
    out = soft_light(img, solid, 1.0)
    return to_pil(to_np(img) * (1 - amount) + to_np(out) * amount)


def _cylinder_zone(a, fabric, rgb, ay, ah, y0, y1, style, part):
    """生成一条「绕身一圈」的 1024×ah 圆柱 UV 横条。

    UV 约定（build_human_glb.py::cylinder_uv）：
      u = 0.5 + atan2(z,x)/2π  →  正面(+Z) = 0.75 → x = 768
      背面 = 0.25 → x = 256 ；右 = 0.5 → x = 512 ；左 = 0/1 → x = 0/1024
    所以正面特写必须放在 x≈768，不能居中——上一版居中导致人像贴在背面，
    正面只看到一块底色，这正是「衣服换不上」的根因。
    """
    W = 1024
    base = fabric_base(fabric, W, ah, rgb)
    # 正面窗口：x 600..936（u 0.586..0.914），中心 768
    fx0, fx1 = 600, 936
    fw = fx1 - fx0
    photo = _photo_band(a, y0, y1, fw, ah)
    photo = tint(photo, rgb, 0.42)
    tex = fabric_base(fabric, fw, ah, rgb)
    photo = soft_light(photo, tex, 0.34)
    photo = dye_soft(photo, rgb, 0.58)      # 每套主色真正主导，8 套一眼可分
    # 左右羽化融进织纹底，不留硬边
    m = np.zeros((ah, W), np.float32)
    m[:, fx0:fx1] = 1.0
    m = cv2.GaussianBlur(m, (0, 0), 26)[..., None]
    zone = blend(base, _paste_centered(base, photo, fx0), np.clip(m * 1.18, 0, 1))
    # 背面/侧面：叠一层暗一点的织纹，模拟背光，避免整圈一个亮度
    sh = np.ones((ah, W), np.float32)
    for x in range(W):
        u = x / W
        d = abs(((u - 0.75 + 0.5) % 1.0) - 0.5)
        sh[:, x] = 1.0 - 0.16 * min(d / 0.5, 1.0)
    zone = to_pil(to_np(zone) * sh[..., None])
    return zone


def _paste_centered(base, strip, x0):
    c = base.copy()
    c.paste(strip, (x0, 0))
    return c


def _draw_face(head_bg, a, skin_rgb, hair_rgb):
    """头部带：正面脸精确落在 x=711..825 / y=12..158，
    与 knead_proj 五部位妆容矩形、FaceDecal、腮红/口红/眼影矩形完全对齐。
    底色是发色→肤色的连续渐变，脸部用椭圆羽化融入，不出现方框贴片。"""
    ph, pw = a.shape[:2]
    W, Hh = 1024, 168
    hair = np.array(hair_rgb, np.float32) / 255.0
    skin = np.array(skin_rgb, np.float32) / 255.0
    yy = np.linspace(0, 1, Hh)[:, None, None]
    grad = hair[None, None, :] * (1 - yy) + skin[None, None, :] * yy
    bg = np.repeat(grad, W, axis=1)
    # 轻微左右明暗，模拟圆柱受光（正面亮、两侧暗）
    xx = np.arange(W, dtype=np.float32) / W
    light = 1.0 - 0.22 * np.abs(((xx - 0.75 + 0.5) % 1.0) - 0.5) / 0.5
    bg = np.clip(bg * light[None, :, None], 0, 1)
    head_bg = to_pil(bg)

    face = Image.fromarray(
        a[int(ph * 0.020):int(ph * 0.175), int(pw * 0.410):int(pw * 0.590)], "RGB"
    ).resize((114, 146), Image.LANCZOS)
    face = lut(face)
    # 头发轮廓盖住脸顶部两角
    d = ImageDraw.Draw(head_bg, "RGBA")
    d.ellipse([690, -74, 846, 18], fill=tuple(hair_rgb) + (215,))
    d.rectangle([628, 0, 700, 14], fill=tuple(hair_rgb) + (185,))
    d.rectangle([836, 0, 900, 14], fill=tuple(hair_rgb) + (185,))
    # 椭圆羽化贴脸
    fm = np.zeros((Hh, W), np.float32)
    cv2.ellipse(fm, ((769, 88), (62, 78), 0), 1.0, -1)
    fm = cv2.GaussianBlur(fm, (0, 0), 11)[..., None]
    tmp = head_bg.copy(); tmp.paste(face, (711, 12))
    return blend(head_bg, tmp, np.clip(fm, 0, 1))


def _style_details(img, style, rgb_top, rgb_bot, rgb_shoe):
    """按款式画结构件：8 套一眼能分出来，而不是同一块布换个色。"""
    d = ImageDraw.Draw(img, "RGBA")
    W, H = img.size
    cx = 768                      # 正面中心
    dark = tuple(int(v * 0.55) for v in rgb_top) + (190,)
    light = tuple(min(255, int(v * 1.45) + 24) for v in rgb_top) + (150,)
    seam = (12, 14, 18, 120)

    if style in ("trench", "coat"):
        # 双排扣 + 翻领 + 腰带
        d.polygon([(cx - 96, 168), (cx - 30, 214), (cx, 236),
                   (cx + 30, 214), (cx + 96, 168)], fill=dark)
        d.line([(cx - 96, 168), (cx - 30, 214), (cx, 236),
                (cx + 30, 214), (cx + 96, 168)], fill=light, width=3, joint="curve")
        for side in (-1, 1):
            for i in range(3):
                by = 250 + i * 62
                bx = cx + side * 34
                d.ellipse([bx - 6, by - 6, bx + 6, by + 6], fill=(18, 20, 24, 220),
                          outline=(186, 176, 152, 170), width=2)
        d.rectangle([600, 438, 936, 452], fill=dark)
        d.rounded_rectangle([cx - 20, 438, cx + 20, 452], radius=3,
                            fill=(20, 22, 26, 230), outline=(190, 178, 150, 190), width=2)
    elif style == "hoodie":
        # 帽绳 + 罗纹袖口 + 袋鼠兜
        d.arc([cx - 74, 160, cx + 74, 246], 0, 180, fill=dark, width=12)
        for side in (-1, 1):
            d.line([(cx + side * 22, 214), (cx + side * 22, 300)], fill=(232, 228, 218, 210), width=3)
        d.rounded_rectangle([cx - 92, 330, cx + 92, 404], radius=14, fill=(14, 16, 20, 70),
                            outline=seam, width=3)
    elif style == "field":
        # 翻盖口袋 + 肩章
        for side in (-1, 1):
            px = cx + side * 92 - 42
            d.rounded_rectangle([px, 268, px + 84, 322], radius=4, fill=dark, outline=light, width=2)
            d.line([(px + 4, 278), (px + 80, 278)], fill=light, width=2)
            d.rectangle([px + 32, 272, px + 48, 282], fill=(196, 184, 140, 200))
        for side in (-1, 1):
            d.rectangle([cx + side * 128 - 18, 170, cx + side * 128 + 18, 184], fill=dark)
    elif style == "leather":
        # 斜拉链 + 翻领 + 银扣
        d.line([(cx - 78, 172), (cx + 46, 440)], fill=(196, 198, 204, 200), width=5)
        d.line([(cx - 74, 172), (cx + 50, 440)], fill=(28, 30, 34, 160), width=2)
        d.polygon([(cx - 96, 168), (cx - 24, 226), (cx - 76, 268)], fill=dark)
        d.polygon([(cx + 96, 168), (cx + 24, 226), (cx + 76, 268)], fill=dark)
    elif style == "knit":
        # 麻花针织竖纹 + 纽扣
        for x in range(604, 936, 18):
            pts = [(x + int(6 * math.sin(y / 16 + x / 18)), y) for y in range(170, 446, 8)]
            d.line(pts, fill=light, width=3, joint="curve")
        for i in range(4):
            by = 230 + i * 56
            d.ellipse([cx - 5, by - 5, cx + 5, by + 5], fill=(150, 136, 112, 200))
    elif style == "denim":
        # 牛仔明线车缝 + 胸袋 + 金属扣
        for x in (620, 660, 880, 916):
            d.line([(x, 172), (x, 444)], fill=(214, 196, 158, 150), width=2)
        for side in (-1, 1):
            px = cx + side * 88 - 34
            d.rounded_rectangle([px, 246, px + 68, 292], radius=3, fill=dark,
                                outline=(214, 196, 158, 170), width=2)
            d.line([(px + 4, 254), (px + 64, 254)], fill=(214, 196, 158, 160), width=2)
        d.line([(cx, 190), (cx, 444)], fill=(196, 186, 160, 180), width=3)
        for i in range(4):
            by = 226 + i * 58
            d.rectangle([cx - 5, by - 5, cx + 5, by + 5], fill=(196, 178, 130, 210))

    elif style == "blazer":
        d.polygon([(cx - 90, 168), (cx, 250), (cx - 40, 330)], fill=dark)
        d.polygon([(cx + 90, 168), (cx, 250), (cx + 40, 330)], fill=dark)
        d.line([(cx, 250), (cx, 444)], fill=seam, width=3)

    # 下装：裤缝 / 裙摆
    if style in ("knit", "blazer"):
        d.line([(cx - 130, 460), (cx - 140, 944)], fill=seam, width=3)
        d.line([(cx + 130, 460), (cx + 140, 944)], fill=seam, width=3)
    else:
        d.line([(cx, 460), (cx, 944)], fill=seam, width=3)
        for side in (-1, 1):
            d.line([(cx + side * 150, 460), (cx + side * 158, 940)], fill=seam, width=2)
    # 鞋
    d.rectangle([600, 950, 936, 1024], fill=tuple(rgb_shoe) + (225,))
    d.line([(600, 950), (936, 950)], fill=light, width=2)
    for sx in (650, 800):
        d.arc([sx, 962, sx + 120, 1012], 195, 345, fill=(225, 220, 205, 90), width=3)

    return Image.alpha_composite(img.convert("RGBA"),
                                 Image.new("RGBA", img.size, (0, 0, 0, 0))).convert("RGB")


def _smooth_seams(img, seams=(168, 451, 950), radius=20):
    """圆柱 UV 是按 y 分带的，带与带之间会有一条横向硬线。
    只在接缝 ±radius 内沿 y 方向做羽化过渡，x 方向不动，纹理不糊。"""
    a = to_np(img)
    for y0 in seams:
        y1, y2 = max(0, y0 - radius), min(a.shape[0], y0 + radius)
        if y2 - y1 < 4: continue
        stripe = a[y1:y2].copy()
        blur = cv2.blur(stripe, (1, y2 - y1))            # 沿 y 方向平均
        yy = np.arange(y1, y2, dtype=np.float32)
        w = np.clip(1.0 - np.abs(yy - y0) / float(radius), 0, 1)[:, None, None]
        a[y1:y2] = stripe * (1 - w * 0.85) + blur * (w * 0.85)
    return to_pil(a)


def build_atlas(card_id, photo_name, fabric, rgb_top, rgb_bot, rgb_shoe, style, label):
    """按圆柱 UV 分区生成 1024² atlas：每套衣服绕身一圈，正面对准 u=0.75。"""
    im = lut(remove_watermark(load_rgb(os.path.join(SRC, photo_name + ".png"))))
    a = np.asarray(im)
    W = H = 1024
    img = fabric_base(fabric, W, H, rgb_top)

    # ---- 四条 UV 带（与 build_human_glb.py::cylinder_uv 的 v = 1-y/1.75 对齐）
    bands = [
        (165, 286, 0.175, 0.545, rgb_top),    # 上衣
        (451, 499, 0.545, 0.930, rgb_bot),    # 下装
        (950, 74,  0.930, 0.992, rgb_shoe),   # 鞋
    ]
    for ay, ah, y0, y1, col in bands:
        z = _cylinder_zone(a, fabric, col, ay, ah, y0, y1, style, card_id)
        img.paste(z, (0, ay))

    # ---- 头部带：肤色/头发底 + 精确落位的正面脸
    head = _draw_face(None, a, (196, 166, 146), (34, 26, 22))
    img.paste(head, (0, 0))

    # ---- 款式结构件（正面窗口内，8 套明显不同）
    img = _style_details(img, style, rgb_top, rgb_bot, rgb_shoe)
    img = _smooth_seams(img)               # 删掉带间横硬线
    # ---- 统一 LUT + 暗角
    img = lut(img, cold=0.09, warm=0.06, desat=0.90, grain=0.010)
    v = np.clip(1.0 - ((np.arange(W) - W / 2) / (W / 2)) ** 2 * 0.08, 0, 1)
    img = to_pil(to_np(img) * v[None, :, None].astype(np.float32))

    out = os.path.join(OUT, f"atlas_{card_id}.png")
    img.save(out, "PNG", optimize=True)
    return img, label


def cylinder_preview(img):
    """模拟「把 atlas 卷到圆柱上，从正面看」：取 u 0.62..0.88 竖条，
    这就是玩家在屏幕正面实际看到的部分。用来自查人像有没有贴错面。"""
    a = np.asarray(img)
    x0, x1 = int(1024 * 0.60), int(1024 * 0.90)
    strip = Image.fromarray(a[:, x0:x1], "RGB")
    return strip.resize((240, 640), Image.LANCZOS)


# ------------------------------------------------------------------ 卡面
def build_card(photo_name, label, out_name):
    im = lut(remove_watermark(load_rgb(os.path.join(SRC, photo_name + ".png"))))
    im = im.resize((384, 512), Image.LANCZOS)
    a = to_np(im)
    h, w = a.shape[:2]
    # 底部渐变压暗，给卡名留位（同时盖掉残余角标区）
    for y in range(int(h * 0.80), h):
        t = (y - h * 0.80) / (h * 0.20)
        a[y] = a[y] * (1 - 0.80 * t) + np.array([0.028, 0.040, 0.056]) * (0.80 * t)
    im = to_pil(a)
    d = ImageDraw.Draw(im, "RGBA")
    d.rectangle([0, int(h * 0.80), w, h], fill=(8, 14, 20, 40))
    d.line([(16, int(h * 0.80)), (w - 16, int(h * 0.80))], fill=(200, 190, 165, 90), width=1)
    d.text((20, h - 58), label, fill=(238, 232, 220, 245))
    d.text((20, h - 34), "CHARACTER  /  WARDROBE  CARD", fill=(150, 175, 190, 190))
    p = os.path.join(OUT, out_name)
    im.convert("RGB").save(p, "JPEG", quality=92, optimize=True)
    return p


# ------------------------------------------------------------------ 世界贴图
def build_world():
    city = lut(remove_watermark(load_rgb(os.path.join(SRC, "city.png"))), grain=0.008)
    city.save(os.path.join(OUT, "city_backdrop.jpg"), "JPEG", quality=90)
    # 从城市背景板裁玻璃幕墙 / 红砖立面，保持同一张图的光照
    a = np.asarray(city)
    h, w = a.shape[:2]
    glass = Image.fromarray(a[:, :int(w * 0.34)], "RGB").resize((1024, 1024), Image.LANCZOS)
    brick = Image.fromarray(a[:, int(w * 0.66):], "RGB").resize((1024, 1024), Image.LANCZOS)
    glass = lut(glass); brick = lut(brick)
    glass.save(os.path.join(OUT, "glass_facade.jpg"), "JPEG", quality=88)
    brick.save(os.path.join(OUT, "brick_wall.jpg"), "JPEG", quality=88)

    for src, dst in [
        ("asphalt_clean_asphalt.jpg", "asphalt.jpg"),
        ("brick_brick_pavement.jpg", "sidewalk.jpg"),
        ("concrete_concrete_floor_02.jpg", "concrete_floor.jpg"),
    ]:
        p = os.path.join(CC0, src)
        if os.path.exists(p):
            t = lut(Image.open(p).convert("RGB"), cold=0.12, warm=0.06, grain=0.008)
            t.save(os.path.join(OUT, dst), "JPEG", quality=88)

    # 自查拼版
    names = ["city_backdrop.jpg", "asphalt.jpg", "brick_wall.jpg",
             "glass_facade.jpg", "sidewalk.jpg", "concrete_floor.jpg"]
    S = 320
    sheet = Image.new("RGB", (S * 3, (S + 22) * 2), (18, 20, 24))
    d = ImageDraw.Draw(sheet)
    for i, n in enumerate(names):
        p = os.path.join(OUT, n)
        if not os.path.exists(p): continue
        t = Image.open(p).convert("RGB"); t.thumbnail((S - 6, S - 6))
        x, y = (i % 3) * S + 3, (i // 3) * (S + 22) + 3
        sheet.paste(t, (x, y)); d.text((x, y + S), n, fill=(210, 210, 210))
    sheet.save(os.path.join(OUT, "preview_world.png"))
    return [n for n in names if os.path.exists(os.path.join(OUT, n))]


def main():
    print("=== v0.8.0 美术打磨：生图 + CC0 + 代码画 ===")
    print(f"  CC0 贴图 {len([f for f in os.listdir(CC0) if f.endswith('.jpg')])} 张")
    imgs = []
    fronts = []
    for card_id, photo, fabric, rt, rb, rs, style, label in SETS:
        img, _ = build_atlas(card_id, photo, fabric, rt, rb, rs, style, label)
        imgs.append((card_id, img))
        fronts.append((card_id, cylinder_preview(img)))
        print(f"  atlas_{card_id:20s} {img.size}  style={style:9s} top={rt}")
        build_card(photo, label, f"card_{card_id}.jpg")
    world = build_world()
    print("  世界贴图:", ", ".join(world))

    # 自查拼版：4x2
    W, H = 256, 256
    sheet = Image.new("RGB", (W * 4, (H + 22) * 2), (14, 16, 20))
    d = ImageDraw.Draw(sheet)
    for i, (cid, img) in enumerate(imgs):
        t = img.resize((W - 6, H - 6), Image.LANCZOS)
        x, y = (i % 4) * W + 3, (i // 4) * (H + 22) + 3
        sheet.paste(t, (x, y)); d.text((x, y + H), cid, fill=(205, 215, 225))
    sheet.save(os.path.join(OUT, "preview_atlas.png"))
    # 正面视角自查：8 套衣服从正面看是否真的不同
    fw, fh = 240, 640
    fsheet = Image.new("RGB", ((fw + 10) * 4, fh + 30), (14, 16, 20))
    fd = ImageDraw.Draw(fsheet)
    for i, (cid, fr) in enumerate(fronts):
        x = i * (fw + 10) + 5
        fsheet.paste(fr, (x, 0)); fd.text((x, fh + 6), cid, fill=(205, 215, 225))
    fsheet.save(os.path.join(OUT, "preview_front.png"))
    print("  自查拼版:", os.path.join(OUT, "preview_atlas.png"), "/ preview_front.png")

    # 同步进仓库（.bin 是原样 PNG 字节，Godot 不导入、进 APK 必达）
    for card_id, *_ in SETS:
        src = os.path.join(OUT, f"atlas_{card_id}.png")
        open(os.path.join(ROOT, "assets", "art", f"atlas_{card_id}.bin"), "wb").write(open(src, "rb").read())
    for n in ["city_backdrop.jpg", "asphalt.jpg", "brick_wall.jpg", "glass_facade.jpg", "sidewalk.jpg"]:
        p = os.path.join(OUT, n)
        if os.path.exists(p):
            open(os.path.join(ROOT, "assets", "world", n), "wb").write(open(p, "rb").read())
    # 卡面底图供 build_cards.py 使用
    cdir = os.path.join(HERE, "card_source")
    os.makedirs(cdir, exist_ok=True)
    for card_id, *_ in SETS:
        src = os.path.join(OUT, f"card_{card_id}.jpg")
        open(os.path.join(cdir, f"{card_id}.jpg"), "wb").write(open(src, "rb").read())
    print("  已同步 assets/art/*.bin  assets/world/*.jpg  tools/card_source/*.jpg")


if __name__ == "__main__":
    main()
