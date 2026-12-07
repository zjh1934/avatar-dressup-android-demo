# 角色规范与妆容贴图

这两个东西是 v0.7.0 从开源项目里「拿过来用上」的落点，不是文档清单。

## `avatar_schema.json` / `.bin`

一份 JSON，Godot 验证壳和 Unity 正式工程**读同一份**。由 `tools/build_avatar_schema.py` 生成，字段来源：

| 字段 | 数量 | 来源 |
|---|---|---|
| `face_sliders` | 46 | angelica-wardrobe `face_morph.py` 的 FACTORS/CAPS 命名 + `slider_scale`；17 项映射到 MakeHuman 34 个 morph，29 项驱动新增的 14 根脸部骨骼 |
| `body_sliders` | 8 | angelica-wardrobe `body_shape.py` 的 GROUPS 与四 flag；`s = 1+(v-128)/128*0.99` |
| `makeup_parts` | 5 | knead_proj `FaceMakeupShader.shader` 的 `DEFINE_PART(1..5)`，每部位 HSB + 旋转/缩放/偏移 |
| `wardrobe_slots` | 14 | Frever `frever-open-wardrobe-*` 服装包分类（haircut/headwear/glasses/makeup/jacket/outfit/pants/skirt/socks/shoes/accessory/jewelry/gloves/bodyface） |
| `quality_tiers` | 4 | GWP `Mobile/BatteryThermal` + waifu-world 四档 |
| `thermal` | 1 | GWP `thermal_rules.json` 的「8 分钟低帧降档 / 5 分钟恢复」 |
| `set_catalog` | 8 | angelica-wardrobe `build_sets.py` 的分组 / 稀有度 / 默认色 / 性别 |
| 整体模型 | — | UMA 的 DNA / Wardrobe Recipe / BlendshapeTransfer / 存读档设计 |

`.bin` 是同一份 JSON 换扩展名。Godot 会把 `*.png` 导入成 `.ctex` 并丢掉原文件，`*.json`/`*.bin` 是未导入的普通文件，`export_presets.cfg` 的 `include_filter` 能把它们原样打进 APK；运行时 `FileAccess.get_file_as_bytes()` 永远拿得到。

## `makeup_*.bin`

5 张 RGBA PNG 的原始字节（换扩展名），由 `tools/build_makeup.py` 代码画出：

| 文件 | 部位 | 尺寸 |
|---|---|---|
| `makeup_brow.bin` | 眉妆 | 96×22 |
| `makeup_eyeshadow.bin` | 眼影 | 96×20 |
| `makeup_iris.bin` | 瞳色 | 84×14 |
| `makeup_lip.bin` | 唇齿 | 48×14 |
| `makeup_facial.bin` | 面纹 | 114×146 |

运行时 `scripts/main.gd::_apply_makeup()` 逐部位做 RGB→HSV、色相 ×(0.5+h)、饱和度 × 浓淡、明度压暗，再 `LayerLinearLight = saturate(B + 2A - 1)` 叠到脸部 UV 区——这是 knead_proj shader 的 CPU 复刻。Unity 侧有等价的 URP HLSL 版 `unity/Assets/Shaders/FaceMakeup_URP.shader`。

## 重新生成

```bash
python3 tools/build_avatar_schema.py   # → avatar_schema.json
cp assets/config/avatar_schema.json assets/config/avatar_schema.bin
python3 tools/build_makeup.py           # → 5 张 .bin + .png
python3 tools/build_human_glb.py        # 改了脸部骨骼必须重跑
python3 tools/build_atlas.py            # 改了 14 槽必须重跑
```

CI 会校验：`face_slider_count >= 40`、`wardrobe_slot_count == 14`、`makeup_part_count == 5`、`human_meta.json` 的 `face_bones >= 12`、APK 内 config 资源 >= 6 份，以及运行时 `[SCHEMA]` / `[BONE]` / `[MAKEUP]` / `[BODY]` 四个标记全部出现。
