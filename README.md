# 写实捏人换装原型（Android · 游戏引擎版）

[![构建 APK 并发布 Release](https://github.com/zjh1934/avatar-dressup-android-demo/actions/workflows/build-apk.yml/badge.svg)](https://github.com/zjh1934/avatar-dressup-android-demo/actions/workflows/build-apk.yml)
![引擎](https://img.shields.io/badge/Godot-4.3-478CBF)
![屏幕](https://img.shields.io/badge/横屏-16%3A9-orange)
![平台](https://img.shields.io/badge/Android-arm64%20%2F%20API%2021%2B-3DDC84)
![许可](https://img.shields.io/badge/license-MIT-blue)

**这一版换成了真正的游戏引擎和真正的 3D 人物模型**：横屏 16:9、左摇杆走动、右侧拖动转视角，角色是带 49 根骨骼和 `Idle / Walk / Run` 动画的 glTF 模型，不是用代码拼出来的几何体。

## 直接下载安装

**APK 直链（永久不变）**

`https://github.com/zjh1934/avatar-dressup-android-demo/releases/download/v0.1.0/avatar-dressup-demo.apk`

[打开 Release 页](https://github.com/zjh1934/avatar-dressup-android-demo/releases/tag/v0.1.0) · [查看 CI 构建记录](https://github.com/zjh1934/avatar-dressup-android-demo/actions)

手机浏览器打开直链 → 下载 → 允许「安装未知来源」→ 安装。安卓 5.0+ / arm64（建议 7.0+ 中端机验收），无联网、无登录、无 Google Play。

> **只卸载这一次**：如果装过上一版 WebView 竖屏原型，那版是 CI 临时签名，与本版固定签名不同，系统会要求先卸载一次。从本版开始，之后每次 CI 出包都可直接覆盖安装，不再卸载。

## 上一版的问题，这一版怎么修的

| 你提的问题 | 这一版的处理 |
|---|---|
| 每次都要卸载重装 | **包名 + 签名双固定**。包名 `com.yuanbao.avatardressup` 写死在 `export_presets.cfg`；`android/debug.keystore` 固化进仓库，CI 每次用同一把钥匙签名。CI 里加了一步强校验：用 `aapt` 比对包名、`apksigner` 比对 APK 证书与仓库 keystore 的 SHA-256，对不上直接构建失败。以后点同一个直链覆盖安装即可 |
| 人是你自己拼的 | 换成**真实 glTF 模型文件** `Soldier.glb`（49 骨骼，4 段动画）。代码只负责加载、播放动画、挂装备，不再逐块生成身体 |
| 人要会动 | `AnimationPlayer` 播放骨骼动画：站着 `Idle`、走动 `Walk`、按「动作」加速 `Run`；场景里另有一只 `Fox.glb` 循环 `Walk` 来回跑。头饰/肩甲/披风/道具挂在 `BoneAttachment3D` 上，跟着骨骼一起摆 |
| 要横版不要竖版 | `project.godot` 设 `window/handheld/orientation=0`（landscape）、1280×720；运行时再调 `DisplayServer.screen_set_orientation`；导出预设 `screen/orientation=0` |

> 顺带说清上一版为什么必须卸载：包名其实一直是固定的，真正变的是**签名**——GitHub Actions 每次用全新 runner，Android debug keystore 都是临时生成的，签名不同系统就不让覆盖。现在 keystore 入库，问题从根上没了。

## 用了什么引擎

**Godot 4.3**（`gl_compatibility` 渲染路径，真·3D 游戏引擎：场景树、Skeleton3D、AnimationPlayer、BoneAttachment3D、PBR 材质、横屏导出）。

选它的原因很实际：这一轮要求「CI 里无人干预自动出包 + Release 直链」，Godot 开源、headless 免许可、导出模板可直接下载；Unity / 团结引擎在 CI 里构建 Android 需要 license 激活文件和额外凭据，UE5 更不可能在 Actions 上轻量出包。所以这一版用 Godot 把**引擎管线真正跑通**。

**正式长线项目仍按之前的结论**：大陆用团结引擎 2.0 + URP（Unity 6 已在中国大陆/港澳下架），写实扫描级角色走 MetaHuman / Character Creator 5，世界资产走 Fab 的 Quixel Megascans。本仓库的交互规格、验收口径、固定签名做法可以直接迁移过去。

## 这一版能玩到什么

- **真 3D 人**：`Soldier.glb`（写实军装人形，49 骨骼）；点「角色」可切到 `CesiumMan.glb`（西装人形）
- **会动**：`Idle / Walk / Run` 随移动自动切换，「动作」按钮切加速；装备随骨骼摆动
- **15 项捏脸/体型**：身高、胖瘦、头大小、肩宽、胸围、腰围、腿长、臂长、肤色、衣色、装备色、金属感、头饰大小、披风长、道具长 → 作用在骨骼缩放、材质参数与外挂装备上
- **换装**：8 套一键套装 + 头饰 / 肩甲 / 披风 / 手持 4 个独立槽位（无 / 轻装 / 重装循环），都是挂在骨骼上的真实 3D 网格
- **横屏世界**：60m × 60m 庭院、地面小路、20 棵树、围墙、天空光与阴影；第三人称跟随相机
- **HUD**：左上角常驻 FPS 与「包名 + 签名固定」标识，方便中端机验收

## 诚实的边界

1. **捏脸还不是五官级**：三个示例模型都没有 morph target / BlendShape，所以当前是「骨骼缩放 + 材质 + 外挂装备」级自定义。真正的脸宽、眼距、鼻高需要换成带 BlendShape 的写实角色（CC5 / MetaHuman）。
2. **模型是演示资产**：`Soldier.glb` 来自 three.js examples（原 Mixamo Vanguard），仅用于原型；`CesiumMan.glb` / `Fox.glb` 来自 Khronos glTF-Sample-Models，CC BY 4.0。正式商用发行前请替换成自有或已授权资产，详见 [assets/models/README.md](assets/models/README.md)。
3. **中文字体**：`assets/fonts/ui_zh.ttf` 是从 Droid Sans Fallback 提取的 UI 用字子集（57 KB，Apache 2.0），避免 Godot 内置字体把中文显示成方块。
4. **没在真机上跑过**：CI 只能证明 Godot 工具链出包成功、模型/字体/签名全部打进 APK、脚本无解析错误。帧率和温度请用中端机实测：连续走动 15 分钟 FPS ≥ 24、机身不发烫。
5. **本期不含**：无缝大世界流式加载、昼夜天气、NPC 任务、联机、物理布料、内购、账号云存档、捏脸数据上传、iOS 包。

## 目录结构

```
.
├── project.godot                 # 横屏 / 渲染 / 主场景
├── export_presets.cfg            # ★ 固定包名 + 固定签名 + 横屏
├── android/debug.keystore        # ★ 入库的演示签名（保证覆盖安装）
├── assets/
│   ├── models/{Soldier,CesiumMan,Fox}.glb   # ★ 真 3D 模型 + 骨骼动画
│   ├── models/README.md          # 来源与许可
│   └── fonts/ui_zh.ttf           # 中文 UI 字体子集
├── scenes/Main.tscn              # 只挂主脚本
├── scripts/main.gd               # 场景、模型、动画、装备、横屏 UI、摇杆
├── .github/workflows/build-apk.yml   # Godot 出包 + 包名/签名强校验 + Release
├── .github/ISSUE_TEMPLATE/bug_report.md
├── RELEASE_NOTES.md / CHANGELOG.md / CONTRIBUTING.md / LICENSE
└── README.md
```

## 本地打开工程

装一个 Godot 4.3 标准版，用「导入项目」选本目录的 `project.godot` 即可，不需要 Android Studio。命令行出包：

```bash
godot --headless --path . --export-debug "Android" avatar-dressup-demo.apk
```

需要本机有 Android SDK（`ANDROID_HOME`）与 Godot 4.3 的 Android 导出模板。

## 发版与直链

- push 到 `main`：自动跑「Godot headless 实际运行主场景 90 帧 → 导出 APK → 包名/签名/横屏强校验 → 上传 artifact」，任一脚本运行时报错直接标红。
- 在 Actions 手动 `Run workflow`：重建同名 `v0.1.0` Release 并覆盖 APK，**直链永久不变**。
- 冒烟测试会在日志里打印 `[SMOKE] _ready ok: model=... bones=49 anims=4`，即人物模型加载成功、骨骼与动画段数可查；这不是静态占位。
- 想真正更新版本时：改 `export_presets.cfg` 里的 `package/version/name` 与 `RELEASE_NOTES.md`，不要改 `package/unique_name`，也不要换 `android/debug.keystore`。

## 验收口径（给外包 / 给自己）

- 覆盖安装：装过旧包后直接点新直链安装，不应提示「签名冲突」或要求卸载
- 横屏：进游戏自动横屏，旋转手机不会变竖屏
- 模型：能看出是完整 3D 人，走动时四肢摆动，静止时有待机动作
- 性能：中端安卓连玩 15 分钟 FPS ≥ 24、机身不烫到握不住
- 交付物必须含**完整工程源码 + 模型/字体的许可凭证**

## 路线图

| 阶段 | 内容 | 状态 |
|---|---|---|
| M1 | WebView 占位原型（v0.1） | ✅ 已被本版替换 |
| M1+ | **Godot 4 引擎版：真 3D 模型 + 骨骼动画 + 横屏 + 固定包名/签名** | ✅ 本仓库 |
| M2 | 300m 连续区域、带 BlendShape 的写实角色、20 套服装、ASTC、三档画质、Addressables 分包 | ⬜ |
| M3 | 软著 / APP 备案 / 隐私合规 / 防沉迷 / TapTap 开放试玩 / Google Play API 36 + AAB | ⬜ |
| M4 | 版号与商业化 | ⬜ |

## 许可

工程代码 MIT，见 [LICENSE](LICENSE)。随包资产各有来源，详见 [assets/models/README.md](assets/models/README.md)。
