## v0.1.0 · 写实真人版可玩 APK

**直接下载（直链永久不变）**：[avatar-dressup-demo.apk](https://github.com/zjh1934/avatar-dressup-android-demo/releases/download/v0.1.0/avatar-dressup-demo.apk)

装到安卓 5.0+ / arm64 手机即可运行，自动横屏，无需联网、无需登录、无需 Google Play。

### 这一版把「真正的写实真人」落实了

- **人不再是拼的**：主角换成 MakeHuman CC0 参数化真人网格，13,380 顶点 / 26,756 三角面，带皮肤 PBR 贴图、头发壳与眼球配件。
- **捏脸是真的**：34 个 glTF morph targets 做顶点位移，17 个双向滑条——脸宽、脸颊、年龄感、颧骨、下颌、下巴长、鼻高、鼻宽、眼大小、嘴宽、肩宽、腰围、腿长、臀围、胸围、肌肉、腹部。打开「捏脸」面板自动切正面脸部特写，能看着脸被推拉变形。
- **人还是会动**：23 根骨骼蒙皮，代码驱动待机呼吸 / 走路摆臂迈腿屈膝 / 加速跑；点「角色」仍可切回带动画的 Soldier / CesiumMan。
- **横屏、固定包名、固定签名**全部保持，装过引擎版可直接覆盖安装，不用卸载。
- **许可干净**：主角色 CC0 可商用，源数据 + 生成脚本全在仓库，CI 离线复现。

### 技术信息

| 项 | 值 |
|---|---|
| 包名 | `com.yuanbao.avatardressup`（固定） |
| 签名 | 仓库内 `android/debug.keystore`，SHA-256 由 CI 强制校验 |
| versionName / versionCode | `0.3.0` / `1` |
| 屏幕 | landscape（横屏） |
| 引擎 | Godot 4.3 · gl_compatibility |
| 真人模型 | `HumanRealistic.glb` · 34 morphs · 23 bones · CC0 |
| 构建 | GitHub Actions · Ubuntu · JDK 17 · Android build-tools 35 |

### CI 保证

每次出包都跑：Godot headless 导入校验 → 主场景实际运行 90 帧 → 日志断言 `[SMOKE] _ready ok: ... morphs=34` 与 `[SMOKE] blend_shape_value called OK` → 导出 APK → `aapt` 校验包名、`apksigner` 比对签名 → 发布。任一环节失败即标红。

### 已知限制

- 是参数化真实人体，不是照片扫描级数字人；要影视级写实需换 MetaHuman / Character Creator 5。
- 头发壳与眼球是挂在头骨骼上的可拆配件，主体脸和身体是真网格。
- 皮肤贴图为程序化生成（保证 CC0 可商用、离线可复现）。
- 本期不含开放世界流式加载、NPC、联机、内购、账号、布料物理、iOS 包。
- CI 证明能启动跑帧、morph 可驱动、出包与签名正确；**真机帧率与温度请实测**。

完整说明见仓库 [README](https://github.com/zjh1934/avatar-dressup-android-demo#readme)。
