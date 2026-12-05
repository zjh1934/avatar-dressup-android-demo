# 写实城市贴图

v0.6.0 把「纯色体块 + 程序化噪声」换成写实素材，专治用户说的「这不还是我的世界吗」。

## 来源分工

| 文件 | 来源 | 内容 |
|---|---|---|
| `city_backdrop.jpg` | **AI 生图** | 2048×1082 写实黄昏街景：玻璃幕墙、红砖高层、商铺暖光、湿路面反光、橙紫晚霞。裁掉底部水印带 + 四角压暗 |
| `brick_wall.jpg` | **AI 生图** | 768×1024 红砖立面，整齐窗格、部分窗内暖光、砖缝细节 |
| `glass_facade.jpg` | **AI 生图** | 1024×1024 深色玻璃幕墙，镜像拼成可平铺方图，带黄昏反射 |
| `asphalt.jpg` | **代码画** | 1024×1024 柏油：骨料颗粒、中/低频色差、细裂纹、湿润反光斑 |
| `sidewalk.jpg` | **代码画** | 1024×1024 人行道混凝土：板缝、水磨石骨料、磨损 |

生成脚本：[`tools/build_world_art.py`](../../tools/build_world_art.py)（生图源图在 `tools/art_source/`，不进 APK）。

```bash
python3 tools/build_world_art.py
```

## 在场景里怎么用

`scripts/main.gd` 的 `_build_world()`：

- `city_backdrop.jpg` → 远处 110×42 的无光照大平面做天际线（`SHADING_MODE_UNSHADED`，避免被夕阳洗灰）
- `brick_wall.jpg` / `glass_facade.jpg` → 12 栋临街建筑立面，`uv1_scale` 分别 (2,3,1) 与 (2,4,1)
- `asphalt.jpg` → 90×90 地面，`uv1_scale` (14,14,1)
- `sidewalk.jpg` → 两侧人行道，`uv1_scale` (8,2,1)

仍保留的几何体：车道虚线、斑马线、路缘、路灯杆、发光灯泡、车身、商铺灯箱、建筑体块与压檐。**建筑仍是 BoxMesh + 写实贴图，不是扫描级 3D 模型** —— 这是当前上限，见下方。

## 与 GTA 的差距（不吹牛）

| 维度 | GTA / 3A 写实 | 本原型 |
|---|---|---|
| 建筑 | 扫描级 3D 模型、真实窗框/空调外机/招牌几何 | 体块 + 写实立面贴图 |
| 路面 | PBR 扫描材质 + 法线 + 视差 + 积水反射 | 代码画 albedo，无 normal/roughness |
| 光照 | 全局光照 / 反射探针 / 实时阴影 | 一盏平行光 + 一盏补光 + 程序化天空 + 暖雾 |
| 资产量 | Quixel Megascans 全库约 23,000 件扫描资产 | 5 张贴图 |

**往上冲的路径已经查证**：Quixel Megascans 自 2026-11-05 起在 Fab 全库永久免费，Fab Standard License 允许任何引擎商用、允许用于 AI 训练，含约 2,700 个建筑模型与 11,000 套扫描 PBR 材质；Poly Haven 全站 CC0、有公开 API 可直接下 glTF / 1K–16K 贴图。[citation:3][citation:6][citation:9][citation:4]

当前沙盒出站策略拦了这些站点的下载域名，**本轮没能直接把扫描 3D 资产拉进 APK**。正式 Unity 工程按 [unity/README.md](../../unity/README.md) 的接入位把体块替换成 Megascans 建筑、把 albedo 换成完整 PBR 三件套即可。

## 授权

- AI 生成素材仅作原型演示、不单独转售、不作为最终商用美术
- 代码画的两张贴图随本仓库 MIT 释出
- 正式发行请替换为自有或已授权素材（Fab Standard License / Poly Haven CC0 均可）
