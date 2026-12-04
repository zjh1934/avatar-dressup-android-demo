# 写实真人捏脸换装原型（Android · Godot 4）

[![构建 APK 并发布 Release](https://github.com/zjh1934/avatar-dressup-android-demo/actions/workflows/build-apk.yml/badge.svg)](https://github.com/zjh1934/avatar-dressup-android-demo/actions/workflows/build-apk.yml)
![真人模型](https://img.shields.io/badge/写实真人-MakeHuman%20CC0-478CBF)
![捏脸](https://img.shields.io/badge/真实顶点变形-34%20morphs-orange)
![引擎](https://img.shields.io/badge/Godot-4.3-478CBF)
![屏幕](https://img.shields.io/badge/横屏-16%3A9-blue)
![许可](https://img.shields.io/badge/license-MIT%20%2B%20CC0-green)

**这一版把「真正的写实真人」落实了**：主角是 MakeHuman CC0 参数化人体网格——13,380 顶点 / 26,756 三角面 / 23 根骨骼蒙皮 / **34 个真实 glTF morph targets**。捏脸滑条直接驱动顶点位移，不是缩放、不是换颜色、不是拼几何体。

## 直接下载安装

**APK 直链（永久不变）**

`https://github.com/zjh1934/avatar-dressup-android-demo/releases/download/v0.1.0/avatar-dressup-demo.apk`

[打开 Release 页](https://github.com/zjh1934/avatar-dressup-android-demo/releases/tag/v0.1.0) · [查看 CI 构建记录](https://github.com/zjh1934/avatar-dressup-android-demo/actions)

手机浏览器打开直链 → 下载 → 允许「安装未知来源」→ 安装。安卓 5.0+ / arm64（建议 7.0+ 中端机验收），无联网、无登录、无 Google Play。

> **只卸载这一次**：如果装过最早期 WebView 竖屏原型，那版是 CI 临时签名，与本版固定签名不同，系统会要求先卸载一次。从 Godot 引擎版开始，之后每次 CI 出包都可直接覆盖安装，不再卸载。

## 这一轮落实了什么

| 之前的短板 | 这一版 |
|---|---|
| 人是拼出来的几何体 / 低模演示角色 | 换成**真实 3D 真人网格**（MakeHuman CC0），带皮肤 PBR 贴图、头发壳、眼球配件，横屏第三人称 |
| 捏脸只是骨骼缩放和材质变色 | **17 个双向滑条 → 34 个真实 morph targets**，`set_blend_shape_value` 做顶点位移插值：脸宽、脸颊、年龄感、颧骨、下颌、下巴长、鼻高、鼻宽、眼大小、嘴宽、肩宽、腰围、腿长、臀围、胸围、肌肉、腹部 |
| 捏脸看不清脸 | 打开「捏脸」面板自动切到**正面脸部特写相机**，能看着脸被推拉变形 |
| 换模型后不会动 | 真人模型带 23 根骨骼，代码驱动 Idle / Walk / Run：摆臂、迈腿、屈膝、呼吸；点「角色」仍可切回带 `Idle/Walk/Run` 动画的 Soldier / CesiumMan |
| 许可不清 | 主角色 **CC0 可商用**，源数据与生成脚本全在仓库，CI 可离线复现 |

## 为什么是 MakeHuman，不是 MetaHuman

查过一圈后选了能在 CI 里离线、无人值守、许可干净地落地的方案：

- **MakeHuman CC0**：真人体解剖网格 + 40 个官方 `.target` 形变文件（脸/身体都有），CC0 1.0，可商用。生成脚本 `tools/build_human_glb.py` 把它们烘焙成带 morph targets + 骨架蒙皮的 GLB。
- **查过但没用的 `facecap.glb`**：three.js 的写实扫描人脸，52 个 ARKit blendshapes，但用了 `EXT_meshopt_compression` + KTX2 贴图，Godot 4.3 导不进来；留作 M2 的通道映射参考。
- **Ready Player Me**：完整真人 + ARKit morph，但免费档是 CC BY-NC 非商用、且需其服务在线，不适合固化进可商用仓库。
- **MetaHuman / Character Creator 5**：才是影视级写实，但需要 Epic/Reallusion 账号与桌面工具，无法在 GitHub Actions 里自动出包。正式长线项目应换成它们（见文末路线图）。

> 正式长线项目仍按之前结论：大陆用团结引擎 2.0 + URP（Unity 6 已在中国大陆/港澳下架），写实角色走 MetaHuman / CC5，世界资产走 Fab 的 Quixel Megascans。本仓库的固定签名做法、morph 滑条规格、验收清单可直接迁移。

## 用了什么引擎

**Godot 4.3**（`gl_compatibility`）：场景树、Skeleton3D、BoneAttachment3D、MeshInstance3D blend shapes、PBR、原生 Android 横屏导出。选它而不是 Unity/UE 的原因很实际——这轮要求 CI 无人值守自动出包 + Release 直链，Godot 开源、headless 免许可、导出模板可直接下载。

## 能玩到什么

- **写实真人**：横屏 16:9，第三人称跟随相机，左摇杆走动、右侧拖动转视角
- **真·捏脸**：17 个滑条，面板打开自动正面特写，拖动即时改变真人网格顶点
- **会动**：23 根骨骼的待机呼吸 / 走路摆臂迈腿 / 加速跑；场景里另有一只循环跑动的 `Fox.glb`
- **换装**：8 套一键套装 + 头饰 / 肩甲 / 披风 / 手持 4 个独立槽位（无 / 轻装 / 重装），都是挂在骨骼上的真实 3D 网格
- **世界**：60m × 60m 庭院、地面小路、20 棵树、围墙、天空光与阴影
- **HUD**：左上角常驻 FPS 与固定包名标识

## 「能跑起来」的证据

CI 每次都会：

1. 用 Godot headless 导入资源，校验 `human_meta.json`（13,380 顶点 / 26,756 面 / ≥30 morphs / ≥20 骨骼）
2. **运行时冒烟测试**：实际跑主场景 90 帧，日志打印 `[SMOKE] _ready ok: ... morphs=34` 和 `[SMOKE] blend_shape_value called OK`，断言 morph 被 Godot 导入且 `set_blend_shape_value` 真能调用，脚本运行时报错即标红
3. 导出 APK，用 `aapt` 校验包名、`apksigner` 比对证书 SHA-256 与仓库 keystore，漂移即失败
4. 重建同名 Release，APK 直链不变

## 目录结构

```
.
├── project.godot                 # 横屏 / 渲染 / 主场景
├── export_presets.cfg            # ★ 固定包名 + 固定签名 + 横屏
├── android/debug.keystore        # ★ 入库的演示签名（保证覆盖安装）
├── assets/models/
│   ├── HumanRealistic.glb        # ★ 写实真人：34 morphs + 23 骨骼 + 皮肤贴图
│   ├── human_meta.json           #   顶点/三角面/morph 名/骨骼名清单
│   ├── {Soldier,CesiumMan,Fox}.glb
│   └── README.md                 #   来源、许可、借鉴与复现说明
├── assets/fonts/ui_zh.ttf        # 中文 UI 字体子集
├── tools/
│   ├── build_human_glb.py        # ★ 从 CC0 源数据生成真人 GLB（离线可复现）
│   └── makehuman_data/           # ★ base.obj + 40 个 .target（CC0）
├── scenes/Main.tscn
├── scripts/main.gd               # 场景、真人模型、morph 捏脸、骨架动画、横屏 UI
├── .github/workflows/build-apk.yml
├── RELEASE_NOTES.md / CHANGELOG.md / CONTRIBUTING.md / LICENSE
└── README.md
```

## 本地打开 / 复现

装 Godot 4.3 标准版，用「导入项目」选 `project.godot` 即可，不需要 Android Studio。重新生成真人模型：

```bash
python3 tools/build_human_glb.py     # 只读仓库内 CC0 源数据，不联网
godot --headless --path . --export-debug "Android" avatar-dressup-demo.apk
```

出包需要本机 Android SDK（`ANDROID_HOME`）与 Godot 4.3 的 Android 导出模板。

## 发版与直链

- push 到 `main`：自动跑「导入校验 → 90 帧冒烟 → 出包 → 包名/签名/横屏强校验 → 上传 artifact」
- 在 Actions 手动 `Run workflow`：重建同名 `v0.1.0` Release 并覆盖 APK，**直链永久不变**
- 改版本只改 `export_presets.cfg` 的 `version/name` 与 `RELEASE_NOTES.md`，**不要改 `package/unique_name`、不要换 `android/debug.keystore`、不要改 tag 和 APK 文件名**

## 验收口径

- 覆盖安装：装过 Godot 引擎版后直接点新直链安装，不应提示签名冲突
- 横屏：自动横屏，旋转手机不变竖屏
- **真人**：能看出是完整人体网格；进「捏脸」自动拉近到正面，拖「鼻宽 / 颧骨 / 下颌 / 肩宽」能看到脸和身体真的变形，不是整体缩放
- **会动**：走动时四肢摆动、静止有呼吸起伏
- 性能：中端安卓连玩 15 分钟 FPS ≥ 24、机身不烫到握不住
- 交付物含完整工程源码、CC0 源数据、模型/字体许可凭证

## 诚实的边界

1. **是参数化真实人体，不是扫描级数字人**：MakeHuman 网格是解剖学正确的真人比例，但没有照片扫描的毛孔/皱纹细节。要影视级写实需换 MetaHuman / CC5，见下。
2. **配件是几何体**：头发壳与眼球是挂在 `head` 骨骼上的可拆配件（MakeHuman hair/eyes proxy 的极简替身），主体脸和身体是真网格，没有用几何体拼人。
3. **没在真机上跑过**：CI 证明引擎启动、主场景跑 90 帧、morph 可驱动、出包与签名校验成功；帧率/温度请用中端机实测。
4. **本期不含**：无缝大世界流式加载、昼夜天气、NPC、联机、物理布料、内购、账号云存档、捏脸数据上传、iOS 包。
5. **皮肤贴图是程序化生成**：为保证 CC0 可商用、离线可复现，没有引入第三方扫描皮肤贴图。

## 路线图

| 阶段 | 内容 | 状态 |
|---|---|---|
| M1 | WebView 占位原型 | ✅ 已替换 |
| M1+ | Godot 4 引擎版：真 3D 模型 / 横屏 / 固定包名签名 | ✅ |
| M1++ | **写实真人：34 个真实 morph 捏脸 + 23 骨蒙皮 + 脸部特写** | ✅ 本仓库 |
| M2 | MetaHuman / CC5 扫描级角色、ARKit 52 通道映射、300m 连续区域、20 套服装、ASTC/LOD/三档画质、分包 | ⬜ |
| M3 | 软著 / APP 备案 / 隐私合规 / 防沉迷 / TapTap 开放试玩 / Google Play API 36 + AAB | ⬜ |
| M4 | 版号与商业化 | ⬜ |

## 许可

工程代码 MIT，见 [LICENSE](LICENSE)。主角色资产为 **MakeHuman Community CC0 1.0**；其余模型与字体各有来源，详见 [assets/models/README.md](assets/models/README.md)。
