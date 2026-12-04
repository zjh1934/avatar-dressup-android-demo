# 写实捏人换装 · 城市街区版（Android）

[![构建 APK 并发布 Release](https://github.com/zjh1934/avatar-dressup-android-demo/actions/workflows/build-apk.yml/badge.svg)](https://github.com/zjh1934/avatar-dressup-android-demo/actions/workflows/build-apk.yml)
![真人](https://img.shields.io/badge/写实真人-34%20morphs-478CBF)
![卡片](https://img.shields.io/badge/PNG%20人物卡服装卡-8%20张-orange)
![街区](https://img.shields.io/badge/城市街区-横屏-blue)
![引擎](https://img.shields.io/badge/Godot%20验证壳%20%2B%20Unity%20正式工程-green)

**这一版对准的是 GTA 那种东西，不是「我的世界」那种东西**：黄昏城市街区（柏油路、斑马线、玻璃幕墙、路灯、路边车辆、天际线）+ 写实 3D 真人（顶点级 morph 捏脸、骨骼动画）+ **PNG 人物卡 / 服装卡衣橱**（点卡，3D 角色实时换装换人）。全部横屏。

## 直接下载安装

**APK 直链（永久不变）**

`https://github.com/zjh1934/avatar-dressup-android-demo/releases/download/v0.1.0/avatar-dressup-demo.apk`

[Release 页](https://github.com/zjh1934/avatar-dressup-android-demo/releases/tag/v0.1.0) · [CI 构建记录](https://github.com/zjh1934/avatar-dressup-android-demo/actions)

安卓 5.0+ / arm64（建议 7.0+ 中端机验收），无联网、无登录、无 Google Play。

> **只卸载这一次**：最早期 WebView 竖屏原型是 CI 临时签名，与本版固定签名不同，装过它要先卸一次；从引擎版起每次 CI 出包都可直接覆盖安装。

## 你提的三件事，这一版的答案

### 1. 「跟我的世界有什么区别」→ 圆锥树庭院已经删了

上一版是圆柱树干 + 圆锥树冠 + 盒子围墙，确实像 Minecraft。现在换成：

- 柏油主路（噪点贴图）、车道虚线、斑马线、两侧抬高的人行道
- 12 栋临街建筑，玻璃幕墙（规则窗格 + 暖光窗）与砖墙贴图交替，带屋顶压檐与发光商铺灯箱
- 16 根路灯（含发光灯泡）、5 辆路边停放车辆
- 黄昏天空、暖色雾、低角度暖光阴影
- 远景用一张写实城市黄昏街景做天际线背景板

**诚实边界**：这是「贴图 + 体块」的街区骨架，不是 Quixel 扫描级城市，达不到 GTA 的真实画质。要真写实，得把 `assets/world/` 换成 Fab / Megascans 的扫描建筑、路面、道具，并做 ASTC、LOD、分块流式加载。这一版证明的是**街区骨架 + 卡片衣橱 + 写实角色**这条管线能跑通。

### 2. 「PNG 人物卡 / 服装卡那种系统」→ 已做成卡片衣橱

`assets/cards/` 里 8 张独立写实卡面（2 张人物卡 + 6 张服装卡），底部横向卡片栏，点一张卡：

- **服装卡** → 3D 角色的装备槽位与材质实时变化
- **人物卡** → 切换 3D 角色模型

这就是商业换装游戏的**双轨**：卡面是 2D 写实立绘（列表/收藏/商店，加载快），3D 是场景里真正会动的人（骨骼动画 + morph 捏脸）。卡面是 AI 生成的概念立绘，3D 角色仍是示例模型，两者**尚未一一对应**；正式项目必须按每张卡制作对应的写实 3D 角色与同骨架服装网格。详见 [assets/cards/README.md](assets/cards/README.md)。

### 3. 「那种游戏引擎给我整上」→ 正式引擎工程在 `unity/`

| 轨道 | 位置 | 作用 |
|---|---|---|
| **验证壳** | 仓库根目录（Godot 4.3） | CI 无人值守自动出包，保证 Release 直链永远有能装的 APK |
| **正式工程** | [`unity/`](unity/README.md) | **Unity 6 / 团结引擎 2.0 + URP**，GTA 式写实长线项目长在这里 |

正式工程已给出：`AvatarCardData`（卡片数据）、`CardWardrobeUIController`（PNG 卡片衣橱）、`AvatarCustomizer`（BlendShape 捏脸 + 共享骨架模块化换装 + 本机存档）、`ThirdPersonAvatarController`（横屏漫游）、`BuildAndroid`（固定包名签名横屏出包）。按 [unity/SETUP.md](unity/SETUP.md) 三步接入你本机的 Unity / 团结引擎。

**为什么 Release 直链上不是 Unity 包**：GitHub Actions 公共 runner 没有 Unity/团结引擎 license 激活文件，跑不了无人值守的 Android 构建。Unity 包在你本机 `-executeMethod AvatarDressUp.Editor.BuildAndroid.Perform` 出；两边包名一致、用同一把签名钥匙时可互相覆盖安装。

引擎结论不变：大陆 **团结引擎 2.0 + URP**（Unity 6 已在大陆/港澳下架），海外 **Unity 6 LTS + URP**，只打旗舰且有 TA 才上 **UE5**；HDRP / UE5 移动端的 Nanite、Lumen 在 Android 上官方都不支持。

## 写实捏人，这一版是真的

主角是 **MakeHuman CC0 参数化人体网格**：13,380 顶点 / 26,756 三角面 / 23 根骨骼蒙皮 / **34 个真实 glTF morph targets**。捏脸滑条直接调 `set_blend_shape_value` 做顶点位移——脸宽、颧骨、鼻高鼻宽、下颌、眼大小、嘴宽、肩宽腰围腿长……不是整体缩放、不是换颜色、不是拼几何体。打开「捏脸」面板相机自动切正面脸部特写，能看着脸被推拉变形。

## 能玩到什么

- 横屏 16:9，左摇杆走动、右侧拖动转视角、第三人称跟随相机
- 写实真人：23 根骨骼代码驱动待机呼吸 / 走路摆臂迈腿 / 加速跑
- **PNG 人物卡 / 服装卡衣橱**：8 张卡，点卡即换装 / 换角色
- 17 个双向捏脸滑条（→34 morph）+ 脸部特写
- 8 套一键套装 + 头饰/肩甲/披风/手持 4 个独立槽位
- 城市街区漫游（柏油路 / 建筑 / 路灯 / 车辆 / 天际线）
- 左上角常驻 FPS；点「动作」切加速；点「角色」切模型

## 「能跑起来」的证据

CI 每次都做：

1. 导入校验：真人网格元数据（13,380 顶点 / ≥30 morphs / ≥20 骨骼）、8 张卡面、5 张街区贴图、字体、keystore 全部存在
2. **运行时冒烟**：Godot headless 实际跑主场景 90 帧，断言 `[SMOKE] _ready ok ... morphs=34`、`set_blend_shape_value` 真能调用、`[CARDS] loaded=8`，脚本报错即标红
3. 导出 APK → `aapt` 校验包名 `com.yuanbao.avatardressup`、`apksigner` 比对证书 SHA-256 与仓库 keystore、校验横屏与卡面/街区资源确实进包
4. 重建同名 `v0.1.0` Release，直链不变

## 目录

```
.
├── project.godot / export_presets.cfg / android/debug.keystore   # Godot 验证壳：横屏 + 固定包名签名
├── assets/
│   ├── models/          # ★ HumanRealistic.glb（34 morph）+ 三个示例模型 + CC0 源数据
│   ├── cards/           # ★ 8 张 PNG 人物卡 / 服装卡
│   ├── world/           # ★ 城市街区贴图与天际线
│   └── fonts/ui_zh.ttf  # 中文 UI 字体子集
├── scripts/main.gd      # 街区、真人、morph 捏脸、卡片衣橱、骨架动画、横屏 UI
├── tools/               # 从 CC0 源数据离线生成真人 GLB
├── unity/               # ★ 正式引擎工程骨架（Unity 6 / 团结引擎 2.0 + URP）
└── .github/workflows/build-apk.yml
```

## 验收口径

- 覆盖安装不提示签名冲突、不用卸载
- 进游戏自动横屏，旋转手机不变竖屏
- 底部能看到 8 张 PNG 卡，点一张 3D 角色立刻变
- 捏脸滑条拖动时脸真的变形，走动时四肢摆动
- 中端安卓连玩 15 分钟 FPS ≥ 24、机身不烫到握不住

## 诚实的边界

1. **街区是贴图 + 体块，不是扫描级资产**；卡面是 AI 概念立绘，3D 角色是 MakeHuman 参数化真人（解剖比例正确，但没有照片扫描的毛孔皱纹）。真 GTA 画质要 MetaHuman / CC5 + Quixel + TA 工时。
2. **卡面与 3D 模型尚未一一对应**：第二张人物卡切的是备选示例模型，不是卡面上的那位角色。
3. **没在真机上跑过**：CI 证明引擎启动、主场景跑 90 帧无脚本错误、卡面与模型都进包、签名可覆盖；帧率与温度请用中端机实测。
4. **本期不含**：无缝大世界流式加载、昼夜天气、NPC、联机、物理布料、内购、账号云存档、iOS 包。
5. `unity/` 的 C# 按 Unity 2022 LTS / Unity 6 通用 API 编写，沙盒无 Unity 无法编译验证；个别版本 API 名称差异按编译器提示微调。

## 路线图

| 阶段 | 内容 | 状态 |
|---|---|---|
| M1++ | 写实真人 34 morph 捏脸 + 横屏 + 固定包名签名 | ✅ |
| M1+++ | **城市街区 + PNG 人物卡/服装卡衣橱 + Unity/团结引擎工程骨架** | ✅ 本仓库 |
| M2 | MetaHuman / CC5 扫描级角色（按卡面一一对应）、Quixel 扫描街区、300m 连续区域、20 套服装、ASTC/LOD/三档画质、Addressables 分包 | ⬜ |
| M3 | 软著 / APP 备案 / 隐私合规 / 防沉迷 / TapTap 开放试玩 / Google Play API 36 + AAB | ⬜ |
| M4 | 版号与商业化 | ⬜ |

## 许可

工程代码 MIT，见 [LICENSE](LICENSE)。主角色 **MakeHuman Community CC0 1.0**；卡面为 AI 生成仅作演示、不单独转售；其余模型与字体来源见 [assets/models/README.md](assets/models/README.md) 与各目录 README。
