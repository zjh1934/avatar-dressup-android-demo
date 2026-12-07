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
SETS = [
    ("char_male",     "male",            "denim_fabric",     (46, 56, 68),   "都市·男"),
    ("char_alt",      "character_master","caban",            (60, 76, 92),   "都市·女"),
    ("coord_trench",  "trench",          "denim_fabric_04",  (62, 66, 72),   "炭灰风衣"),
    ("coord_hoodie",  "hoodie",          "cotton_jersey",    (184, 72, 52),  "周末卫衣"),
    ("coord_field",   "field",           "caban",            (76, 107, 74),  "户外夹克"),
    ("coord_leather", "leather",         "floral_jacquard",  (24, 26, 30),   "夜行黑"),
    ("coord_knit",    "knit",            "curly_teddy_natural",(230,214,189),"奶油针织"),
    ("coord_coat",    "coat",            "crepe_satin",      (140, 58, 48),  "暖冬大衣"),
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
        return tint(lut(canvas), rgb, 0.34)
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
def _tile_strip(a, y0, y1, x0, x1, w, h, tile=256):
    """从定妆照正中央裁一条「纯衣服」窄条（不含背景），
    保持比例缩到 tile 宽后横向平铺，避免拉伸糊掉，也不会带进街景黑块。"""
    ph, pw = a.shape[:2]
    crop = a[int(ph * y0):int(ph * y1), int(pw * x0):int(pw * x1)]
    unit = Image.fromarray(crop, "RGB").resize((tile, h), Image.LANCZOS)
    strip = Image.new("RGB", (w, h))
    for x in range(0, w, tile):
        strip.paste(unit, (x, 0))
    return strip


def build_atlas(card_id, photo_name, fabric, rgb, label):
    im = lut(remove_watermark(load_rgb(os.path.join(SRC, photo_name + ".png"))))
    a = np.asarray(im)
    ph, pw = a.shape[:2]
    W = H = 1024
    base = fabric_base(fabric, W, H, rgb)

    # ---- 身体：整张人物一次连续展开（无分段、无横硬线、无重复图案）
    x0, x1 = int(pw * 0.245), int(pw * 0.755)
    crop = a[:, x0:x1]
    pm = person_mask(im)[:, x0:x1]
    BW = 560
    person = Image.fromarray(crop, "RGB").resize((BW, H), Image.LANCZOS)
    mask = Image.fromarray((np.clip(pm, 0, 1) * 255).astype(np.uint8)).resize(
        (BW, H), Image.LANCZOS)
    canvas = base.copy()
    canvas.paste(person, ((W - BW) // 2, 0))
    mm = np.zeros((H, W), np.float32)
    mm[:, (W - BW) // 2:(W + BW) // 2] = np.asarray(mask).astype(np.float32) / 255.0
    mm = cv2.GaussianBlur(mm, (0, 0), 9)
    img = blend(base, canvas, np.clip(mm * 1.30, 0, 1)[..., None])
    img = soft_light(img, base, 0.20)   # 织纹补高频

    # ---- 头部：同一张照片的头部横条作底（色调天然连续），居中贴清晰大脸
    head_bg = lut(Image.fromarray(a[0:int(ph * 0.20)], "RGB").resize((W, 168), Image.LANCZOS))
    face = lut(Image.fromarray(
        a[int(ph * 0.018):int(ph * 0.185), int(pw * 0.395):int(pw * 0.605)], "RGB"
    ).resize((300, 168), Image.LANCZOS))
    head_bg.paste(face, ((W - 300) // 2, 0))
    fm = np.zeros((168, W), np.float32)
    fm[:, (W - 300) // 2:(W + 300) // 2] = 1.0
    fm = cv2.GaussianBlur(fm, (0, 0), 10)[..., None]
    head_zone = blend(img.crop((0, 0, W, 168)), head_bg, np.clip(fm, 0, 1))
    img.paste(head_zone, (0, 0))

    # ---- 轻量结构线 + 统一 LUT + 暗角
    img = draw_garment(img, card_id, rgb)
    img = lut(img, cold=0.09, warm=0.06, desat=0.90, grain=0.010)
    v = np.clip(1.0 - ((np.arange(W) - W / 2) / (W / 2)) ** 2 * 0.10, 0, 1)
    img = to_pil(to_np(img) * v[None, :, None].astype(np.float32))

    out = os.path.join(OUT, f"atlas_{card_id}.png")
    img.save(out, "PNG", optimize=True)
    return img, label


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
    for card_id, photo, fabric, rgb, label in SETS:
        img, _ = build_atlas(card_id, photo, fabric, rgb, label)
        imgs.append((card_id, img))
        print(f"  atlas_{card_id:20s} {img.size}  photo={photo:18s} fabric={fabric}")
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
    print("  自查拼版:", os.path.join(OUT, "preview_atlas.png"))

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
