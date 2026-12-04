# 正式目标引擎工程：Unity 6 / 团结引擎 2.0 + URP

这是**你说的「那种游戏引擎」**的工程骨架：GTA 式写实 3D 自由世界 + 写实捏人 + PNG 人物卡/服装卡系统，正式项目应该长在这个工程里。

> **双轨说明**：仓库根目录的 Godot 工程是「CI 能无人值守自动出包」的验证壳，用来保证 Release 直链上永远有一个能装的 APK；`unity/` 才是长期演进的正式引擎工程。两者共用同一套卡面、同一套交互规格、同一个包名 `com.yuanbao.avatardressup`。

## 引擎选型（不变）

| 场景 | 引擎 |
|---|---|
| 中国大陆正式项目 | **团结引擎 2.0 + 中国资源商店**（Unity 6 已在中国大陆/港澳下架，海外商店 2026-03-31 起对大陆账号关闭） |
| 海外 / Google Play | **Unity 6 LTS + URP** |
| 只打旗舰骁龙、有专职 TA、预算 ≥60 万 | UE5 + MetaHuman 原生管线 |

渲染管线一律 **URP**：HDRP 在 Android 上官方标「不支持」，UE5 移动端 Nanite/Lumen 官方同样标「否」。写实感不靠引擎开关，靠下面的资产与 TA 调光。

## 目录

```
unity/
├── Packages/manifest.json              # URP / UGUI / Addressables / TMP
├── SETUP.md                            # 从零搭到出包的逐步操作
└── Assets/
    ├── Scripts/
    │   ├── AvatarCardData.cs            # 卡片 ScriptableObject（人物卡/服装卡）
    │   ├── CardWardrobeUIController.cs  # PNG 卡片衣橱 UI，点卡即换
    │   ├── AvatarCustomizer.cs          # BlendShape 捏脸 + 共享骨架模块化换装 + 本机存档
    │   └── ThirdPersonAvatarController.cs  # 横屏第三人称漫游
    ├── Editor/BuildAndroid.cs           # 命令行固定包名/签名/横屏出包
    ├── Fonts/ui_zh.ttf                  # 中文 UI 字体子集
    └── StreamingAssets/Cards/           # 8 张 PNG 人物卡 / 服装卡
```

## 卡片系统怎么工作

商业换装游戏都是**双轨**：卡面是 2D 写实立绘（列表/收藏/商店，加载快），3D 是场景里真正会动的角色（骨骼动画 + morph 捏脸）。

- `CardWardrobeUIController` 从 `StreamingAssets/Cards` 异步读卡面，横向铺成卡片栏，点击发事件；
- `AvatarCustomizer.EquipOutfit()` 把服装网格的 `bones` 重映射到主骨架，**所有装备共享一个 Animator**，这是 Unity 换装不穿模的标准做法；
- `AvatarCustomizer.SetMorph()` 直接调 `SkinnedMeshRenderer.SetBlendShapeWeight()` 驱动顶点级捏脸；
- 捏脸数据只存本机 `persistentDataPath`，不上传人脸/网格。

## 写实资产接入位（这一步必须买美术和 TA 工时）

| 位置 | 换什么 |
|---|---|
| 人物 | MetaHuman（UE 5.6 起允许用于任意引擎、可商用）或 Character Creator 5 导出的写实角色，要求带 BlendShape / morph target |
| 服装 | 按每张服装卡制作绑到同一骨架的 SkinnedMeshRenderer 网格，4–6 万面角色 / 3–8 千面单套服装 |
| 城市 | Fab 上的 Quixel Megascans 扫描建筑、路面、道具，替换 `assets/world/` 的程序化贴图 |
| 贴图 | 全量 ASTC（皮肤 6×6、场景 8×8），关 Read/Write，Mipmap Streaming |
| 分包 | Addressables / Play Asset Delivery 按区域与服装包切分 |
| 性能 | 三档画质、Adaptive Performance 应对热降频、LOD、真机 Profiler |

## 诚实的边界

1. 这是**工程骨架**，不是双击就能跑的完整 Unity 工程：Unity 的 `ProjectSettings/`、`UserSettings/` 和场景文件必须在编辑器里生成，按 [SETUP.md](SETUP.md) 三步接入。
2. C# 脚本按 Unity 2022 LTS / Unity 6 通用 API 编写，沙盒里没有 Unity 无法编译验证；个别版本若有 API 名称差异，导入后按编译器提示微调即可。
3. GitHub Actions **不能**无 license 自动出 Unity/团结引擎的 Android 包，所以 Release 直链上的 APK 仍是 Godot 验证壳；Unity 包按 SETUP.md 在本机 `BuildAndroid.Perform` 出。
4. 卡面是 AI 生成的概念立绘，3D 角色仍是示例模型，两者尚未一一对应；正式项目必须按卡面制作对应写实 3D 角色。
