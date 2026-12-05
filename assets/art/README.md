# 贴身写实服装 atlas

这 8 份 1024×1024 的 PNG 字节（存成 `.bin`）**不是卡面、不是 UI 素材**，是直接贴在 3D 真人网格表面的「衣服」。

## 为什么存在

v0.5.0 及以前把上衣做成 `BoxMesh`、帽子做成 `CylinderMesh`、鞋做成 `BoxMesh` 扣在人体外面，人变成一个红色方盒子 —— 用户截图里那个「我的世界」方块人就是这么来的。

v0.6.0 起全部删除：衣服 = 人体网格表面本身的贴图。这样：

- 人体曲线保留（不再是方盒子）
- 34 个 morph 顶点捏脸照常生效（顶点变形，贴图跟着走）
- 23 骨骼蒙皮动画照常生效
- 永不存在「衣服穿模 / 装备和身体不同步」
- 换装只是换一张贴图，移动端开销极小

## UV 约定（必须与 `tools/build_human_glb.py` 一致）

```
u = 0.5 + atan2(z, x) / 2π     正面(+Z)=0.75  背面(-Z)=0.25  右侧=0.5  左侧=0/1
v = 1 - y / 1.75               头顶=0  脚底=1
```

| v 区间 | 对应身体 | 画的内容 |
|---|---|---|
| 0.000–0.165 | 头 | AI 生成的写实人脸（正面 u≈0.75）+ 代码画的头发 |
| 0.165–0.440 | 躯干 + 手臂 | 上衣布料、领口、门襟、纽扣、口袋、袖口 |
| 0.440–0.935 | 腿 | 下装布料、裤中缝、腰线 |
| 0.935–1.000 | 脚 | 皮革鞋、鞋面高光 |

## 每张图里有什么

- **布料**：斜纹 / 针织 / 皮革 / 牛仔 / 呢料 6 种，织纹用正弦与噪声叠出来，带垂直褶皱明暗、纤维颗粒
- **服装结构**：V 形领口、门襟竖线、7 颗纽扣、对称口袋、袖口、裤中缝、腰线、鞋面横纹
- **配件**：按 PNG 卡里 10 个部位状态画帽子、眼镜、披风、手套、手持、吊坠
- **体积光**：按 u 做圆柱明暗，正面亮、侧面暗
- **颜色**：来自 `assets/cards/cards.json` 的 `top` / `bottom` / `shoes` / `skin` / `hair` / `gloss`

## 生成

```bash
python3 tools/build_human_glb.py   # 人体 GLB + 圆柱 UV（改了 UV 必须重跑）
python3 tools/build_atlas.py       # 生图裁脸 + 代码画布料 → 8 张 atlas + atlas_preview.png
python3 tools/build_world_art.py   # 世界贴图（见 ../world/README.md）
```

`tools/art_output/preview_atlas.png` 是 8 张的拼版，用来肉眼检查有没有贴歪。**注意 atlas 是 UV 展开图，横着看是一条条布带，贴到圆柱人体上才是穿衣服的样子** —— 别把它当立绘看。

## 运行时合成

`scripts/main.gd` 的 `_compose_look_texture()`：

1. `FileAccess.get_file_as_bytes()` 读 `.bin` 里的原始 PNG → `Image.load_png_from_buffer()`。
   **为什么是 `.bin` 不是 `.png`**：Godot 会把 `*.png` 导入成 `.ctex` 并丢掉原文件，导出 APK 后 `res://assets/art/*.png` 就读不到字节；
   改成 `.bin` 后它是未导入的普通文件，`export_presets.cfg` 的 `include_filter` 能把它原样打进包，Android 上永远拿得到 CPU 图，
   同时绕开 VRAM 压缩纹理 `Texture2D.get_image()` 返回 null 的坑。
2. 服装卡：把头部 UV 区 `blit_rect` 成当前人物卡的写实脸（点服装卡只换衣服）
3. 按 10 部位状态 + 7 项外观细项 `fill_rect` 叠加半透明层
4. `blend_rect` 合成 → `ImageTexture.create_from_image()` → 人体材质 `albedo_texture`

日志打 `[ATLAS] compose ok id=... face=... slots=10`，CI 强制断言这行出现。

## 来源与授权

- 脸部：AI 生成的写实立绘（`tools/art_source/char_*_real.jpg`），仅作原型演示、不单独转售
- 其余：本仓库原创代码绘制，随 MIT 释出
- 正式发行请替换为自有或已授权的写实人脸与布料扫描贴图；Fab 上的 Quixel Megascans 自 2026-11-05 起全库免费、Fab Standard License 可商用，含大量 PBR 织物与皮肤材质
