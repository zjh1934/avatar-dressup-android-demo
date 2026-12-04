## v0.1.0 · 游戏引擎版可玩 APK

**直接下载（直链永久不变）**：[avatar-dressup-demo.apk](https://github.com/zjh1934/avatar-dressup-android-demo/releases/download/v0.1.0/avatar-dressup-demo.apk)

装到 arm64 安卓手机即可运行（模板 minSdk 21，建议 7.0+ 中端机验收），自动横屏，无需联网、无需登录、无需 Google Play。

### 这一版改了什么

- **不用卸载了**：包名 `com.yuanbao.avatardressup` 写死，签名用的 `android/debug.keystore` 固化进仓库；CI 每次用 `aapt` 比对包名、`apksigner` 比对证书 SHA-256，漂移就构建失败。装过旧包直接覆盖安装即可。
- **不再是拼出来的人**：换成真实 glTF 模型 `Soldier.glb`（49 根骨骼、4 段动画），代码只负责加载与播放。
- **人会动**：站着 `Idle`、走动 `Walk`、按「动作」加速 `Run`；头饰/肩甲/披风/手持道具挂在骨骼上跟着摆；场景里还有一只循环跑动的 `Fox.glb`。
- **改成横屏**：1280×720 landscape，左摇杆走动、右侧拖动转视角、右下四个按钮（动作 / 捏脸 / 换装 / 角色）。
- **换了真引擎**：Godot 4.3（Skeleton3D / AnimationPlayer / BoneAttachment3D / PBR），CI headless 自动出包。

### 能玩到

15 项捏脸与体型滑条、8 套一键套装、4 个独立装备槽位、第三人称庭院漫游、左上角常驻 FPS 与固定包名标识。

### 技术信息

| 项 | 值 |
|---|---|
| 包名 | `com.yuanbao.avatardressup`（固定） |
| 签名 | 仓库内 `android/debug.keystore`，SHA-256 由 CI 强制校验 |
| versionName / versionCode | `0.2.0` / `1` |
| minSdk / targetSdk | 由 Godot 4.3 模板决定（21 / 34，aapt 实测） |
| 架构 | arm64-v8a |
| 屏幕 | landscape（横屏） |
| 引擎 | Godot 4.3 · gl_compatibility |
| 资源 | 3 个带骨骼动画的 GLB + 中文 UI 字体子集，全部打进 APK |
| 构建 | GitHub Actions · Ubuntu · JDK 17 · Android build-tools 35 |

### 已知限制

- 示例模型**没有 BlendShape**，所以捏脸是骨骼缩放 / 材质 / 外挂装备级，还不是五官级；真正的脸宽、眼距、鼻高要换带 morph target 的写实角色。
- 模型为演示资产（Soldier 来自 three.js examples / Mixamo；CesiumMan、Fox 为 Khronos CC BY 4.0），正式商用前需替换成自有或已授权角色。
- 本期不含开放世界流式加载、NPC、联机、内购、账号、布料物理、iOS 包。
- CI 保证出包、包名签名、模型与字体全部打包成功；**真机帧率与温度请实测**。

完整说明见仓库 [README](https://github.com/zjh1934/avatar-dressup-android-demo#readme)。
