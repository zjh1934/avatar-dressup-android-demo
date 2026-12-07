# 正式目标引擎工程：Unity 6 / 团结引擎 2.0 + URP

这是长期演进的正式工程骨架：GTA 式写实 3D 自由世界 + 写实捏人 + **I 社式 PNG 人物卡/服装卡系统**。

> **双轨**：仓库根目录的 Godot 工程是「CI 能无人值守自动出包」的验证壳，保证 Release 直链上永远有能装的 APK；`unity/` 才是正式项目。两者共用同一套卡面、同一套卡片数据、同一套交互规格、同一个包名 `com.yuanbao.avatardressup`。

## 引擎选型（不变）

| 场景 | 引擎 |
|---|---|
| 中国大陆正式项目 | **团结引擎 2.0 + 中国资源商店**（Unity 6 已在中国大陆/港澳下架，海外商店 2026-03-31 起对大陆账号关闭） |
| 海外 / Google Play | **Unity 6 LTS + URP** |
| 只打旗舰骁龙、有专职 TA、预算 ≥60 万 | UE5 + MetaHuman 原生管线 |

渲染管线一律 **URP**：HDRP 在 Android 上官方标「不支持」，UE5 移动端 Nanite/Lumen 官方同样标「否」。写实感不靠引擎开关，靠资产与 TA 调光。

## 卡片系统对标 I 社

I 社（AI 少女 / PlayHome / 恋活 / HS2）用 Unity，人物卡是 **PNG + 内嵌角色数据**（脸部滑条、骨骼、肤色、瞳色、发型、服装 ID、挂点、颜色、材质光泽、插件扩展），读卡时引擎实时重建整个 3D 人；服装卡单独存搭配。[来源见根目录 `assets/cards/README.md`]

本工程同构实现：

| 文件 | 作用 |
|---|---|
| `Scripts/AvatarCardCodec.cs` | 扫描 PNG chunk 读 `tEXt:avatarcard`，base64 → JSON → 结构体；`cards.json` 明文回退 |
| `Scripts/CardWardrobeUIController.cs` | 底部卡片栏；点人物卡全重建，点服装卡保留脸型；选中高亮 + toast + 状态栏 |
| `Scripts/AvatarCustomizer.cs` | `ApplyCard()`：17 组 BlendShape 权重 → 肤色/发色/瞳色/妆容 → 10 部位服装颜色与光泽；共享骨架模块化换装；捏脸数据只存本机 |
| `Scripts/ThirdPersonAvatarController.cs` | 竖屏第三人称漫游（底部摇杆 / 上半屏转视角） |
| `Scripts/AvatarCardData.cs` | 卡片 ScriptableObject（编辑器里配卡） |
| `Editor/BuildAndroid.cs` | 命令行固定包名 / 签名 / 竖屏出包 |
| `StreamingAssets/Cards/` | 8 张带数据的 PNG + `cards.json` |

**关键**：卡不是「换张图」。`CardWardrobeUIController.ActivateCard()` 从同一张 PNG 解出数据 → `AvatarCustomizer.ApplyCard()` 把整套 morph 权重、颜色、部位状态写回角色，卡面只是封面。

## 目录

```
unity/
├── Packages/manifest.json              # URP / UGUI / Addressables / TMP
├── SETUP.md                            # 从零搭到出包的逐步操作
└── Assets/
    ├── Scripts/  AvatarCardCodec / CardWardrobeUIController / AvatarCustomizer /
    │             ThirdPersonAvatarController / AvatarCardData
    ├── Editor/BuildAndroid.cs
    ├── Fonts/ui_zh.ttf
    └── StreamingAssets/Cards/          # 8 张 PNG 数据卡 + cards.json + README
```

## 写实资产接入位（必须买美术和 TA 工时）

| 位置 | 换什么 |
|---|---|
| 人物 | MetaHuman（UE 5.6 起允许用于任意引擎、可商用）或 Character Creator 5 导出的写实角色，带 BlendShape；按每张人物卡一一对应 |
| 服装 | 按 10 个部位制作绑到同一骨架的 SkinnedMeshRenderer 网格；4–6 万面角色 / 3–8 千面单套服装 |
| 城市 | Fab 上的 Quixel Megascans 扫描建筑、路面、道具，替换 `assets/world/` 的程序化贴图 |
| 妆容 | 眼影 / 腮红 / 口红 / 晒痕做成可叠加贴图与材质参数，而非单一颜色 |
| 贴图 | 全量 ASTC（皮肤 6×6、场景 8×8），关 Read/Write，Mipmap Streaming |
| 分包 | Addressables / Play Asset Delivery 按区域与服装包切分 |
| 性能 | 三档画质、Adaptive Performance 应对热降频、LOD、真机 Profiler |


## v1.0.0：贴身写实服装（与验证壳同构）

用户截图里那个「红色方盒子」是把上衣做成 `BoxMesh` 扣在人体外面造成的。正式工程同样不能用几何体假装衣服：

- `StreamingAssets/Atlases/atlas_<id>.png` × 8：贴在真人网格圆柱 UV 上的写实服装图，由 `tools/build_atlas.py` 用「AI 生图裁脸 + 代码画布料」生成
- `AvatarCustomizer.ApplyCardWithAtlas()`：读卡后异步加载对应 atlas 赋给 `_BaseMap`，人物卡连脸一起换、服装卡只换衣服
- `CardWardrobeUIController` 已改为调用这个接口
- 接入的写实角色必须按 `tools/build_human_glb.py` 的圆柱 UV 约定展开（`u = 0.5 + atan2(z,x)/2π`，`v = 1 - y/1.75`），否则衣服会贴歪；MetaHuman / CC5 导出时需在 DCC 里重展这套 UV 或改用分区材质
- 正式版应把 atlas 升级成独立 PBR 服装网格（共享骨架 SkinnedMeshRenderer）+ 布料物理，贴图只作为降级档


## v1.0.0：直接接入 5 个开源项目的内核（不是再列一遍清单）

本轮把用户给的 10 个仓库里的**可读源码**真的搬进了工程，Godot 验证壳已由 CI 跑通：

| 新增文件 | 来源 | 搬了什么 |
|---|---|---|
| `Assets/Shaders/FaceMakeup_URP.shader` | huailiang/knead_proj `FaceMakeupShader.shader` (MIT) | 五部位妆容 / RGB↔HSV / Rot2d / LayerLinearLight，Built-in CG → URP HLSL |
| `Assets/Scripts/FaceDecal.cs` | xieliujian/UnityDemo_Avatar2 `FaceDecal.cs` / `Face.shader` | `TransformUV(rotation, translate, scale)` 贴花 UV 矩阵 + 五部位参数下发 |
| `Assets/Scripts/AvatarPartSwap.cs` | xieliujian/UnityDemo_Avatar2 `Character.ChangePart` | 14 部位共享骨架、动态 bones/rootBone/localBounds、多材质、ClearPart |
| `Assets/Scripts/AvatarSchema.cs` | UMA / Frever / angelica-wardrobe 数据模型 | 读 `avatar_schema.json`：46 滑条 / 14 槽 / 5 妆容 / 8 体型 / 4 画质 / 8 套装 |
| `Assets/Scripts/QualityTiers.cs` | Pritom11556/GWP `thermal_rules.json` + waifu-world | 四档画质持久化 + 低帧率持续 8 分钟自动降档 / 5 分钟恢复 |
| `StreamingAssets/Config/` | 与 Godot 同一份 | `avatar_schema.json` + 5 张妆容贴图 |
| `StreamingAssets/Atlases/` | 与 Godot 同一份 | 8 张贴身写实服装 atlas |

Godot 侧同步：`tools/build_avatar_schema.py` / `build_makeup.py` / `build_human_glb.py`（新增 14 根脸部骨骼，37 骨骼总）/ `build_atlas.py`（14 槽）/ `scripts/main.gd`（骨骼捏脸、妆容 HSB、体型驱动衣服形变）。

**下一步**：把 `AvatarPartSwap` 整体换成 UMA 3 的 `DynamicCharacterAvatar.SetWearableItem`（自带网格合并、贴图合批、BlendshapeTransfer、LOD、Addressables）；把 MakeHuman 参数化网格换成自有 MetaHuman / CC5 写实高模。**GitHub 不会送写实角色资产**，这一点资料里已经点明。

## 诚实的边界

1. 这是**工程骨架**，不是双击就能跑的完整 Unity 工程：`ProjectSettings/`、`UserSettings/` 和场景文件必须在编辑器里生成，按 [SETUP.md](SETUP.md) 三步接入。
2. C# 按 Unity 2022 LTS / Unity 6 通用 API 编写，沙盒里没有 Unity 无法编译验证；个别版本若有 API 名称差异，导入后按编译器提示微调即可。
3. GitHub Actions **不能**无 license 自动出 Unity/团结引擎的 Android 包，所以 Release 直链上的 APK 仍是 Godot 验证壳；Unity 包按 SETUP.md 在本机 `BuildAndroid.Perform` 出。
4. 卡面是 AI 生成的概念立绘，3D 角色仍是示例/参数化模型，两者尚未一一对应；正式项目必须按卡面制作对应写实 3D 角色。
5. 捏脸细度（34 morph + 7 外观项）远不到 I 社上百项（颚骨角度、内外眼角、异色瞳、瞳孔高光、晒痕、刘海角度）；数据格式与重建管线已铺好，缺的是资产与 TA 工时。
