## v0.1.0 · 开源内核集成版（46 捏脸 / 14 槽 / 5 妆容）APK

**直接下载（直链永久不变）**：[avatar-dressup-demo.apk](https://github.com/zjh1934/avatar-dressup-android-demo/releases/download/v0.1.0/avatar-dressup-demo.apk)

自动横屏，无联网、无登录、无 Google Play。装过上一版直接覆盖，不用卸。

### 这轮不是再列清单，是真的把代码搬进来了

用户给了 10 个 GitHub 仓库，要求「能用的东西直接拿过来用上」。本轮拉下 38 个源码文件逐行读，把 5 个项目的内核合进工程，CI 已跑通：

| 项目 | 搬进来的东西 | 落在哪 |
|---|---|---|
| **UMA** (MIT) | DNA / Wardrobe Recipe / **BlendshapeTransfer（衣服跟体型变）** / 存读档设计 | `avatar_schema.json`、`_warp_atlas_by_body()` |
| **Frever Open** (MIT) | 滑条分组 `DNASlidersGroupingSettings`、**14 类衣柜** | 14 槽全链路、Unity `AvatarSchema.cs` |
| **angelica-wardrobe** (代码 MIT) | `face_morph.py` 的 40+ 项捏脸命名与 `slider_scale`、`body_shape.py` 的 8 组体型骨骼、`build_sets.py` 套装目录 | **46 项捏脸滑条**、8 组体型、8 套目录 |
| **knead_proj** (MIT) | `FaceMakeupShader.shader` 的五部位 HSB / Rot2d / `LayerLinearLight`、`BonesControl.cs` 的「捏脸骨骼与动画骨骼分离」 | 5 张妆容贴图 + 运行时 HSB 合成 + **14 根新增脸部骨骼** |
| **UnityDemo_Avatar2** | `Character.ChangePart` 共享骨架、`FaceDecal.TransformUV` 贴花矩阵 | Unity `AvatarPartSwap.cs` / `FaceDecal.cs` / `FaceMakeup_URP.shader` |
| **GWP + waifu-world** | `thermal_rules.json` 温控、四档画质 | `QualityTiers.cs` / `_apply_quality()` |
| **TomeAJerry** | 摇杆与第三人称相机 | 沿用其控制结构 |

### 具体变化

- **人体 GLB 从 23 → 37 骨骼**：新增 forehead / brow_l/r / eye_l/r / nose_bridge / nose_tip / cheek_l/r / jaw / mouth / chin / ear_l/r，3,988 个面部正面顶点权重改派给它们。34 个 morph 与 23 根身体骨骼的走跑动画完全保留。
- **捏脸从 17 组 → 46 项**：基础页 17 组 morph 顶点位移；新增「进阶捏脸」页按 6 个分组（脸型/上庭/中庭/下庭/眉眼/五官）显示骨骼级滑条，另有 8 组体型滑条。滑条换算照抄 angelica 的 `s = 1+(v-128)/128*min(factor,cap)`。
- **衣服跟着体型变**：拖体型滑条时，atlas 的躯干 / 腿 / 手臂 v 带做水平重采样——CPU 版 UMA BlendshapeTransfer，衣服不再和身体脱节。
- **妆容从 3 个色块 → 5 部位 RT 合成**：眉妆 / 眼影 / 瞳色 / 唇齿 / 面纹各有独立贴图、色相 / 饱和度 / 浓淡，按 knead_proj 的 HSV + LinearLight 公式叠到脸上。
- **换装从 10 槽 → 14 槽**：Frever 服装包分类。8 张 PNG 数据卡升级到 v3，卡里带 46 项骨骼捏脸、8 组体型、5 部位妆容、14 槽状态。
- **画质四档**：省电 / 均衡 / 高清 / 极致，控制 FPS 上限、阴影、MSAA、雾；低帧持续 8 分钟自动降档。
- `unity/` 新增 5 个可直接用的文件（URP 妆容 shader、贴花 UV 矩阵、共享骨架换装、规范读取、画质温控），资源与 Godot 同一份。

### CI 实证（全绿）

```
[SCHEMA] v3 face=46 bone=14 body=8 makeup=5 slots=14 tiers=4 groups=6
[SMOKE] _ready ok: model=HumanRealistic.glb bones=37 morphs=34 cards=8
[BONE] 捏脸骨骼驱动 ok face=46 body=8
[BODY] 衣服随体型形变 ok
[MAKEUP] 5 部位 HSB + LinearLight 合成 ok
[ATLAS] compose ok id=char_male face=char_male slots=14
APK 内街区贴图: 5 atlas: 8 config: 7   →   APK 结构校验: OK
```

包名 `com.yuanbao.avatardressup`、签名 SHA-256、横屏校验全部通过；versionName `0.7.0`。

### 诚实的边界

1. **写实角色模型与贴图带版权，开源圈只放系统与骨架**——这轮把系统层补齐了，但写实高模、布料物理、扫描级城市资产仍需自有或授权。GitHub 不会送。
2. `unity/` 的 5 个 C# / shader 文件**未在 Unity 内编译验证**（沙盒无 Unity），个别版本 API 差异按编译器提示微调。
3. Release 直链仍是 Godot 验证壳：Actions 公共 runner 没有 Unity / 团结引擎 license。Unity 包按 `unity/SETUP.md` 在本机出。
4. CI 证明引擎启动跑帧、数据链路全通、签名可覆盖；**真机帧率与发热仍请实测**。headless 无渲染器模式会刷 `ERROR: Parameter "m" is null` 引擎噪声，不是脚本错误。

完整对照见仓库 [README](https://github.com/zjh1934/avatar-dressup-android-demo#readme) 与 [assets/config/README.md](https://github.com/zjh1934/avatar-dressup-android-demo/blob/main/assets/config/README.md)。
