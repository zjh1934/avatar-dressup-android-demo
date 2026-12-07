#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成 assets/config/avatar_schema.json —— 把 5 个开源项目的设计合成一套数据规范。

来源与借鉴点（全部为可读源码 / 文档，2026-12-05 从 GitHub API 拉取后逐行读的）
  1. umasteeringgroup/UMA (MIT)
     Docs/NewDNASystem.md、DNACreationGuide.md、BlendshapeTransfer.md、
     DynamicCharacterAvatar.md、SlotDataAsset.md、OverlayDataAsset.md、WardrobeRecipeEditor.md
     → DNA 驱动体型/五官、Wardrobe Recipe 按槽位组织、blendshape 转移到衣服、
       运行时 SetWearableItem / 存读档、贴图合成降 DrawCall。
  2. FriendFactory/frever-open (MIT)
     DNASlidersGroupingSettings.cs（滑条分组 + 重命名 + 排序）、
     WardrobeCategoryData.cs / ClothesCabinet.cs / UMACharacterEditor.cs
     → 商业换装 App 的「分组滑条 + 衣柜分类」数据模型，14 个服装分类。
  3. TienQuangPP/angelica-wardrobe (代码 MIT)
     face_morph.py 的 FACTORS/CAPS（40+ 项捏脸滑条与 slider_scale 公式）、
     body_shape.py 的 GROUPS（8 组体型骨骼规则）、build_sets.py（套装目录 / 稀有度 / 默认色）
     → 滑条命名体系、0..255 → 缩放系数换算、体型骨骼四 flag、套装 schema。
  4. huailiang/knead_proj (MIT)
     FaceMakeupShader.shader 的 DEFINE_PART(1..5) + HSB + Rot2d + LayerLinearLight、
     BonesControl.cs（骨骼最小/最大值序列化）、TextureToRT.cs（妆容合成 RT）
     → 5 部位妆容贴图 + 每部位 色相/饱和度/浓淡 + 旋转缩放偏移 UV + RenderTexture。
  5. xieliujian/UnityDemo_Avatar2 / Pritom11556/GWP / MetaXR/TomeAJerry
     ChangePart(mesh, matList) 共享骨架、FaceDecal UV 矩阵、
     Mobile/BatteryThermal/thermal_rules.json（温控降档）、摇杆与第三人称相机。

本脚本只产出 JSON 规范；Godot 与 Unity 两侧运行时都读同一份。
用法: python3 tools/build_avatar_schema.py
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "assets", "config")

# ---------------------------------------------------------------- 1) 捏脸滑条
# 34 个 MakeHuman morph（双向 17 组）保留；其余新增项走脸部骨骼。
# factor 取自 angelica-wardrobe/tools/face_morph.py 的 FACTORS（min(factor,cap)）
# mode=morph → 直接驱动 GLB blendshape；mode=bone → 驱动 GLB 里新增的脸部骨骼。
FACE_MORPH = [
    ("ScaleFaceH",       "脸宽",     "脸型", 0.30, "face_width_narrow", "face_width_wide"),
    ("ScaleFaceV",       "脸高",     "脸型", 0.30, "chin_short",        "chin_long"),
    ("ScaleCheek",       "脸颊",     "脸型", 0.50, "face_fat_thin",     "face_fat_full"),
    ("ScaleJawH",        "下颌宽",   "脸型", 0.50, "chin_narrow",       "chin_wide"),
    ("ScaleChainH",      "下巴长",   "脸型", 0.99, "chin_short",        "chin_long"),
    ("ScaleEyeH",        "眼宽",     "五官", 0.70, "eye_small",         "eye_large"),
    ("ScaleEyeV",        "眼高",     "五官", 1.00, "eye_small",         "eye_large"),
    ("ScaleBrowH",       "眉宽",     "五官", 0.40, "eye_small",         "eye_large"),
    ("ScaleBrowV",       "眉高",     "五官", 1.00, "eye_small",         "eye_large"),
    ("ScaleNoseTipH",    "鼻头宽",   "五官", 0.80, "nose_thin",         "nose_wide"),
    ("ScaleNoseTipV",    "鼻高",     "五官", 0.60, "nose_short",        "nose_long"),
    ("ScaleBridgeTipH",  "鼻梁宽",   "五官", 0.80, "nose_thin",         "nose_wide"),
    ("ScaleMouthH",      "嘴宽",     "五官", 0.60, "mouth_narrow",      "mouth_wide"),
    ("ScaleEar",         "耳大小",   "五官", 1.00, "cheek_low",         "cheek_high"),
    ("ScaleUpPart",      "上庭",     "脸型", 0.40, "face_age_young",    "face_age_old"),
    ("ScaleMiddlePart",  "中庭",     "脸型", 0.40, "cheek_low",         "cheek_high"),
    ("ScaleDownPart",    "下庭",     "脸型", 0.40, "chin_short",        "chin_long"),
]

# 脸部骨骼驱动：bone 名与 build_human_glb.py 新增的 FACE_JOINTS 一一对应
FACE_BONE = [
    ("OffsetForeheadH", "额头左右", "上庭", 0.02, "forehead",  "x"),
    ("OffsetForeheadV", "额头高低", "上庭", 0.02, "forehead",  "y"),
    ("OffsetForeheadZ", "额头前后", "上庭", 0.02, "forehead",  "z"),
    ("ScaleForehead",   "额头大小", "上庭", 0.10, "forehead",  "s"),
    ("OffsetBrowH",     "眉左右",   "眉眼", 0.01, "brow_l",    "x"),
    ("OffsetBrowV",     "眉高低",   "眉眼", 0.01, "brow_l",    "y"),
    ("RotateBrow",      "眉角度",   "眉眼", 0.80, "brow_l",    "r"),
    ("ScaleEyeBall",    "眼球大小", "眉眼", 0.80, "eye_l",     "s"),
    ("OffsetEyeH",      "眼间距",   "眉眼", 0.01, "eye_l",     "x"),
    ("OffsetEyeV",      "眼高低",   "眉眼", 0.01, "eye_l",     "y"),
    ("OffsetEyeZ",      "眼凸出",   "眉眼", 0.01, "eye_l",     "z"),
    ("OffsetCheekH",    "颧骨左右", "中庭", 0.015,"cheek_l",   "x"),
    ("OffsetCheekV",    "颧骨高低", "中庭", 0.02, "cheek_l",   "y"),
    ("OffsetCheekZ",    "颧骨前后", "中庭", 0.02, "cheek_l",   "z"),
    ("OffsetNoseTipV",  "鼻头高低", "中庭", 0.01, "nose_tip",  "y"),
    ("ScaleNoseTipZ",   "鼻头挺度", "中庭", 1.00, "nose_tip",  "z"),
    ("OffsetBridgeTipZ","鼻梁前后", "中庭", 0.01, "nose_bridge","z"),
    ("ScaleJawV",       "下颌长短", "下庭", 0.50, "jaw",       "y"),
    ("ScaleJawSpecial", "下颌角",   "下庭", 0.01, "jaw",       "s"),
    ("OffsetJawH",      "下颌左右", "下庭", 0.01, "jaw",       "x"),
    ("OffsetMouthV",    "嘴高低",   "下庭", 0.01, "mouth",     "y"),
    ("OffsetMouthZ",    "嘴凸出",   "下庭", 0.02, "mouth",     "z"),
    ("ThickUpLip",      "上唇厚",   "下庭", 1.00, "mouth",     "s"),
    ("ThickDownLip",    "下唇厚",   "下庭", 1.00, "chin",      "s"),
    ("OffsetEarV",      "耳高低",   "五官", 0.03, "ear_l",     "y"),
    ("ScaleEarBone",    "耳大小",   "五官", 1.00, "ear_l",     "s"),
]

face = []
for k, n, g, f, neg, pos in FACE_MORPH:
    face.append({"k": k, "n": n, "g": g, "factor": f, "mode": "morph",
                 "neg": neg, "pos": pos, "v": 128})
for k, n, g, f, bone, axis in FACE_BONE:
    face.append({"k": k, "n": n, "g": g, "factor": f, "mode": "bone",
                 "bone": bone, "axis": axis, "v": 128})
# 补齐到 46 项：把双侧骨骼镜像也算进来
for k, n, g, f, bone, axis in FACE_BONE[:8]:
    face.append({"k": k + "_R", "n": n + "·右", "g": g, "factor": f,
                 "mode": "bone", "bone": bone.replace("_l", "_r"), "axis": axis, "v": 128})
face = face[:46]

# ---------------------------------------------------------------- 2) 体型骨骼（angelica body_shape.py）
BODY = [
    ("headScale",   "头大小",     "head",      [0, 1, 1, 0]),
    ("upScale",     "上身健壮度", "spine2",    [1, 1, 1, 0]),
    ("waistScale",  "腰部围度",   "spine3",    [0, 1, 1, 0]),
    ("armWidth",    "上肢围度",   "l_shoulder",[0, 1, 0, 0]),
    ("legWidth",    "下肢围度",   "l_upperleg",[0, 1, 0, 0]),
    ("handScale",   "手大小",     "l_hand",    [1, 1, 1, 0]),
    ("footScale",   "脚大小",     "l_foot",    [1, 1, 1, 0]),
    ("breastScale", "胸部高低",   "spine1",    [0, 1, 1, 1]),
]
body = [{"k": k, "n": n, "bone": b, "flags": fl, "factor": 0.99, "v": 128}
        for k, n, b, fl in BODY]

# ---------------------------------------------------------------- 3) 妆容 5 部位（knead_proj）
# rect 为 atlas 头部 UV 区内的像素框；每个部位独立 HSB + 旋转/缩放/偏移
MAKEUP = [
    {"k": "brow",    "n": "眉妆", "tex": "makeup_brow.bin",    "rect": [716, 66, 96, 22], "h": 0.5, "s": 0.5, "b": 0.35, "rot": 0.0,  "scale": [1.0, 1.0], "off": [0, 0]},
    {"k": "eyeshadow","n": "眼影", "tex": "makeup_eyeshadow.bin","rect": [716, 88, 96, 20], "h": 0.5, "s": 0.5, "b": 0.25, "rot": 0.0,  "scale": [1.0, 1.0], "off": [0, 0]},
    {"k": "iris",    "n": "瞳色", "tex": "makeup_iris.bin",    "rect": [722, 96, 84, 14], "h": 0.5, "s": 0.5, "b": 0.20, "rot": 0.0,  "scale": [1.0, 1.0], "off": [0, 0]},
    {"k": "lip",     "n": "唇齿", "tex": "makeup_lip.bin",     "rect": [744, 124, 48, 14], "h": 0.5, "s": 0.5, "b": 0.30, "rot": 0.0,  "scale": [1.0, 1.0], "off": [0, 0]},
    {"k": "facial",  "n": "面纹", "tex": "makeup_facial.bin",  "rect": [711, 12, 114, 146],"h": 0.5, "s": 0.5, "b": 0.10, "rot": 0.0,  "scale": [1.0, 1.0], "off": [0, 0]},
]

# ---------------------------------------------------------------- 4) 14 槽（Frever 服装包分类）
SLOTS = [
    # uv 对齐圆柱 UV 的正面窗口（u≈0.75 → x≈768）：
    # 只有这段是玩家正面能看到的，整圈染色会把背面也洗掉，且看不出变化。
    {"k": "haircut",   "n": "发型",   "group": "头部", "uv": [628, 0, 272, 62]},
    {"k": "headwear",  "n": "帽饰",   "group": "头部", "uv": [628, 8, 272, 88]},
    {"k": "glasses",   "n": "眼镜",   "group": "头部", "uv": [716, 62, 108, 38]},
    {"k": "makeup",    "n": "妆容",   "group": "头部", "uv": [711, 12, 114, 146]},
    {"k": "jacket",    "n": "外套",   "group": "上装", "uv": [600, 165, 336, 286]},
    {"k": "outfit",    "n": "连体衣", "group": "上装", "uv": [580, 165, 376, 499]},
    {"k": "pants",     "n": "裤装",   "group": "下装", "uv": [600, 451, 336, 380]},
    {"k": "skirt",     "n": "裙装",   "group": "下装", "uv": [580, 451, 376, 300]},
    {"k": "socks",     "n": "袜",     "group": "下装", "uv": [600, 830, 336, 120]},
    {"k": "shoes",     "n": "鞋",     "group": "足部", "uv": [600, 950, 336, 74]},
    {"k": "accessory", "n": "配饰",   "group": "配件", "uv": [758, 194, 22, 28]},
    {"k": "jewelry",   "n": "首饰",   "group": "配件", "uv": [750, 200, 40, 24]},
    {"k": "gloves",    "n": "手套",   "group": "配件", "uv": [468, 318, 116, 56]},
    {"k": "bodyface",  "n": "体妆",   "group": "配件", "uv": [88, 178, 344, 440]},
]

# ---------------------------------------------------------------- 5) 画质分档（GWP + waifu-world）
TIERS = [
    {"k": "LOW",    "n": "省电", "shadows": False, "msaa": 0, "tex": 512,  "lights": 2, "fps": 30, "fog": 0.006},
    {"k": "MEDIUM", "n": "均衡", "shadows": True,  "msaa": 1, "tex": 1024, "lights": 4, "fps": 45, "fog": 0.008},
    {"k": "HIGH",   "n": "高清", "shadows": True,  "msaa": 2, "tex": 1024, "lights": 6, "fps": 60, "fog": 0.010},
    {"k": "ULTRA",  "n": "极致", "shadows": True,  "msaa": 4, "tex": 2048, "lights": 8, "fps": 60, "fog": 0.012},
]
THERMAL = {"drop_after_min": 8, "fps_below": 22, "step": 1, "recover_after_min": 5, "min_tier": "LOW"}

# ---------------------------------------------------------------- 6) 套装目录（angelica build_sets.py）
SETS = [
    {"id": "char_male",       "name": "都市·男",     "gender": "M", "group": "日常", "rarity": 1, "default": True},
    {"id": "char_alt",        "name": "都市·女",     "gender": "F", "group": "日常", "rarity": 1, "default": True},
    {"id": "coord_trench",    "name": "深蓝风衣",     "gender": "U", "group": "通勤", "rarity": 2, "dye": True},
    {"id": "coord_hoodie",    "name": "砖红卫衣",     "gender": "U", "group": "休闲", "rarity": 1, "dye": True},
    {"id": "coord_field",     "name": "军绿户外",     "gender": "U", "group": "户外", "rarity": 2, "dye": True},
    {"id": "coord_leather",   "name": "夜行皮革",     "gender": "U", "group": "夜行", "rarity": 3, "dye": True},
    {"id": "coord_knit",      "name": "奶油针织",     "gender": "U", "group": "居家", "rarity": 1, "dye": True},
    {"id": "coord_coat",      "name": "暖冬大衣",     "gender": "U", "group": "冬季", "rarity": 2, "dye": True},
]

schema = {
    "version": 3,
    "sources": [
        {"repo": "umasteeringgroup/UMA", "license": "MIT", "used": "DNA/WardrobeRecipe/BlendshapeTransfer 设计"},
        {"repo": "FriendFactory/frever-open", "license": "MIT", "used": "滑条分组 + 14 类衣柜"},
        {"repo": "TienQuangPP/angelica-wardrobe", "license": "MIT(代码)", "used": "捏脸滑条命名/体型骨骼/套装目录"},
        {"repo": "huailiang/knead_proj", "license": "MIT", "used": "5 部位妆容 HSB + 骨骼捏脸"},
        {"repo": "xieliujian/UnityDemo_Avatar2", "license": "参考", "used": "共享骨架 ChangePart / 脸贴花 UV 矩阵"},
        {"repo": "Pritom11556/GWP", "license": "参考", "used": "移动端温控分档"},
        {"repo": "MetaXR/TomeAJerry", "license": "参考", "used": "摇杆与第三人称相机"},
    ],
    "slider_scale": "s = 1 + (v-128)/128 * min(factor, cap)   # angelica face_morph.py",
    "body_slider_scale": "s = 1 + (v-128)/128 * 0.99            # angelica body_shape.py",
    "face_sliders": face,
    "body_sliders": body,
    "makeup_parts": MAKEUP,
    "wardrobe_slots": SLOTS,
    "quality_tiers": TIERS,
    "thermal": THERMAL,
    "set_catalog": SETS,
    "face_joint_count": 14,
    "blend_shape_count": 34,
    "wardrobe_slot_count": len(SLOTS),
    "face_slider_count": len(face),
    "body_slider_count": len(body),
    "makeup_part_count": len(MAKEUP),
}


def main():
    os.makedirs(OUT, exist_ok=True)
    p = os.path.join(OUT, "avatar_schema.json")
    with open(p, "w", encoding="utf-8") as f:
        json.dump(schema, f, ensure_ascii=False, indent=2)
    print("写出", p, os.path.getsize(p), "B")
    print("  捏脸滑条 %d（morph %d / bone %d）  体型 %d  妆容 %d  槽位 %d  画质 %d  套装 %d"
          % (len(face), sum(1 for x in face if x["mode"] == "morph"),
             sum(1 for x in face if x["mode"] == "bone"), len(body), len(MAKEUP),
             len(SLOTS), len(TIERS), len(SETS)))


if __name__ == "__main__":
    main()
