## v0.1.0 · 贴身写实服装 + 写实城市版 APK

**直接下载（直链永久不变）**：[avatar-dressup-demo.apk](https://github.com/zjh1934/avatar-dressup-android-demo/releases/download/v0.1.0/avatar-dressup-demo.apk)

自动横屏，无联网、无登录、无 Google Play。

### 这一版修的是「方块人」

上一版把上衣做成 `BoxMesh`、帽子做成 `CylinderMesh`、鞋做成 `BoxMesh` 扣在真人网格外面，人直接被盖成一个红色方盒子；城市也全是纯色体块。用户截图里那句「这不还是我的世界吗」是对的。

**整条思路翻掉**：衣服不再用几何体拼，改成贴在真人网格表面的写实贴图（atlas）。

- **删除全部方块装备**：上衣 / 裤子 / 鞋 / 帽子 / 发壳 / 眼球球壳，一个不留
- **8 张贴身写实 atlas**：AI 生成的写实人脸裁进头部 UV；代码画出斜纹/针织/皮革/牛仔/呢料布料、织纹、褶皱、领口、门襟、纽扣、口袋、裤中缝、皮革鞋高光；按卡数据画帽子、眼镜、披风、手套、手持
- **圆柱 UV 严格对齐**：`u = 0.5 + atan2(z,x)/2π`，`v = 1 - y/1.75`，人体 GLB 与 atlas 由同一套约定生成
- **人体曲线 / 34 morph 捏脸 / 23 骨骼动画一个不丢**，永不穿模
- **点服装卡只换衣服、脸保留**：头部 UV 沿用人物卡的写实脸（I 社 coordinate 卡语义）
- **10 部位 + 7 外观项运行时合成**：按当前卡颜色在 atlas 上叠加半透明层，切无/轻/重装与肤色/发色/腮红/口红/眼影都真实生效
- **写实城市**：AI 生图的黄昏街景天际线、红砖与玻璃幕墙立面；代码画的柏油骨料裂纹湿反光、混凝土人行道板缝
- **卡面升级**：2 张人物卡换成与 atlas 同源的写实立绘

atlas 存成 `.bin`（原始 PNG 字节只换扩展名）：Godot 会把 `*.png` 导入成 `.ctex` 并丢掉原文件，改成 `.bin` 后由 `include_filter` 原样打进 APK，运行时 `FileAccess` + `Image.load_png_from_buffer()` 永远拿得到 CPU 图，同时绕开 Android VRAM 压缩纹理 `get_image()` 返回 null 的坑。

### 美术资源来源

- **AI 生图**：城市街景、建筑立面、男女写实全身立绘（`tools/art_source/`）
- **代码画图**：布料织纹、皮肤毛孔、柏油、混凝土、atlas 运行时合成
- **网上 CC0 资产**：已查证 Quixel Megascans 自 2026-11-05 起在 Fab 全库永久免费、可商用可用于 AI 训练，Poly Haven 全站 CC0；当前环境出站策略拦了下载域名，正式工程按 `unity/README.md` 接入

### 正式引擎工程

[`unity/`](https://github.com/zjh1934/avatar-dressup-android-demo/tree/main/unity) 同步接入 atlas：`AvatarCustomizer.ApplyCardWithAtlas()` 读卡后异步加载 `StreamingAssets/Atlases/atlas_<id>.png` 赋给 `_BaseMap`，`CardWardrobeUIController` 已改为调用该接口。按 [SETUP.md](https://github.com/zjh1934/avatar-dressup-android-demo/blob/main/unity/SETUP.md) 接入 Unity 6 / 团结引擎 2.0 + URP。

### 技术信息

| 项 | 值 |
|---|---|
| 包名 | `com.yuanbao.avatardressup`（固定） |
| 签名 | 仓库内 `android/debug.keystore`，SHA-256 由 CI 强制校验 |
| versionName / versionCode | `0.6.0` / `1` |
| 屏幕 | landscape（横屏，1280×720） |
| 验证壳引擎 | Godot 4.3 · gl_compatibility |
| 正式引擎工程 | `unity/`（Unity 6 / 团结引擎 2.0 + URP） |
| 资源 | 真人 GLB（34 morph / 23 骨骼）+ 8 份 atlas(.bin) + 8 张 PNG 数据卡 + 5 张世界贴图 + 中文字体 |

### CI 保证

8 张卡的内嵌数据校验 → 8 张 atlas PNG 头校验（1024×1024 RGB）+ 人体 UV 约定一致性检查 → Godot headless 导入校验（34 morph / 23 骨骼）→ 主场景跑 90 帧，断言 `morphs=34`、`set_blend_shape_value called OK`、`[CARDS] loaded=8`、`[CARD] id=char_male`、`[CARD] activated=0`、**`[ATLAS] compose ok`** → 导出 APK → `aapt` 校验包名、`apksigner` 比对签名、卡面纹理 / 8 份 atlas(.bin) / 街区贴图进包 → 发布。任一环节失败即标红。

### 已知限制

- **仍不是 I 社 / GTA 画质**：人体是 MakeHuman 参数化网格（13,380 顶点，比例正确但无扫描毛孔皱纹），衣服是贴图而非独立布料网格，没有布料物理；捏脸项与服装资产量差几个数量级。
- 建筑仍是 BoxMesh + 写实立面贴图，不是扫描级 3D 模型；路面无 normal / roughness 贴图。
- 卡面与 3D 身形尚未一一对应；`unity/` 的 C# 未在 Unity 内编译验证。
- Release 直链仍是 Godot 验证壳（Actions 无 Unity license），Unity 包按 SETUP.md 在本机出。
- CI 证明引擎启动、跑帧、卡片数据读出重建、atlas 合成、签名可覆盖；**真机帧率与温度请实测**。headless 无渲染器模式会刷 `ERROR: Parameter "m" is null` 这类引擎级噪声，不是脚本错误。

完整说明见仓库 [README](https://github.com/zjh1934/avatar-dressup-android-demo#readme)。
