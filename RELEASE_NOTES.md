## v0.1.0 · 写实街区 + PNG 卡片衣橱版 APK

**直接下载（直链永久不变）**：[avatar-dressup-demo.apk](https://github.com/zjh1934/avatar-dressup-android-demo/releases/download/v0.1.0/avatar-dressup-demo.apk)

装到安卓 5.0+ / arm64 手机即可运行，自动横屏，无需联网、无需登录、无需 Google Play。

### 这一版冲着 GTA 那种东西去，不是「我的世界」

- **圆锥树庭院删了**：换成黄昏城市街区——柏油主路、车道虚线、斑马线、两侧人行道、12 栋玻璃幕墙/砖墙临街建筑、发光商铺灯箱、16 根路灯、5 辆路边车辆、写实城市天际线背景板、暖色雾与低角度夕阳。
- **PNG 人物卡 / 服装卡系统**：底部横向卡片栏，8 张独立写实卡面（2 张人物卡 + 6 张服装卡），点一张卡，3D 角色实时换装或换人。卡面是 2D 立绘，3D 是会动的真人，这就是商业换装游戏的双轨。
- **写实捏人是真的**：MakeHuman CC0 真人网格，13,380 顶点 / 26,756 面 / 23 骨骼 / **34 个真实 morph targets**，17 个双向滑条做顶点级变形，捏脸面板自动切正面特写。
- **人会动**：23 根骨骼驱动待机呼吸 / 走路摆臂迈腿 / 加速跑；点「角色」可切带 `Idle/Walk/Run` 动画的示例模型。
- **正式引擎工程**：仓库新增 `unity/`——Unity 6 / 团结引擎 2.0 + URP 骨架（卡片数据、卡片衣橱 UI、BlendShape 捏脸、共享骨架模块化换装、第三人称漫游、固定包名签名出包脚本），见 [unity/SETUP.md](https://github.com/zjh1934/avatar-dressup-android-demo/blob/main/unity/SETUP.md)。
- 横屏、固定包名 `com.yuanbao.avatardressup`、固定签名全部保持，装过引擎版可直接覆盖安装。

### 技术信息

| 项 | 值 |
|---|---|
| 包名 | `com.yuanbao.avatardressup`（固定） |
| 签名 | 仓库内 `android/debug.keystore`，SHA-256 由 CI 强制校验 |
| versionName / versionCode | `0.4.0` / `1` |
| 屏幕 | landscape（横屏，1280×720） |
| 验证壳引擎 | Godot 4.3 · gl_compatibility |
| 正式引擎工程 | `unity/`（Unity 6 / 团结引擎 2.0 + URP） |
| 资源 | 真人 GLB（34 morph）+ 8 张 PNG 卡面 + 5 张街区贴图 + 中文 UI 字体子集，全部打进 APK |
| 构建 | GitHub Actions · Ubuntu · JDK 17 · Android build-tools 35 |

### CI 保证

导入校验（真人网格 34 morph、8 张卡面、5 张贴图）→ Godot headless 主场景实际跑 90 帧 → 日志断言 `morphs=34`、`set_blend_shape_value called OK`、`[CARDS] loaded=8` → 导出 APK → `aapt` 校验包名、`apksigner` 比对签名、卡面与街区资源确实进包 → 发布。任一环节失败即标红。

### 已知限制

- **街区是贴图 + 体块，不是 Quixel 扫描级城市**，达不到真正的 GTA 画质；卡面是 AI 概念立绘，3D 角色是参数化真人，两者尚未一一对应。
- 正式项目应换 MetaHuman / Character Creator 5 角色 + Fab 的 Megascans 街区，并做 ASTC / LOD / 分包 / 三档画质。
- **Release 直链上的包仍是 Godot 验证壳**：GitHub Actions 无 Unity/团结引擎 license，Unity 包需按 SETUP.md 在本机出。
- 本期不含无缝大世界流式加载、昼夜天气、NPC、联机、物理布料、内购、账号云存档、iOS 包。
- CI 证明能启动跑帧、卡片衣橱构建成功、资源进包、签名可覆盖；**真机帧率与温度请实测**。

完整说明见仓库 [README](https://github.com/zjh1934/avatar-dressup-android-demo#readme)。
