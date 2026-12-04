# 变更记录

## [0.2.0] - 2026-12-04 · 游戏引擎版（Release tag 仍为 v0.1.0，直链不变）

### 修复
- **覆盖安装**：固定 `package/unique_name="com.yuanbao.avatardressup"`，把 `android/debug.keystore` 固化进仓库，CI 增加 `aapt` 包名校验与 `apksigner` 证书 SHA-256 比对，杜绝签名漂移导致必须卸载。
- **横屏**：`project.godot` 设 `window/handheld/orientation=0`（1280×720），运行时 `DisplayServer.screen_set_orientation`，导出预设 `screen/orientation=0`。

### 变更
- 引擎从 WebView + three.js 换成 **Godot 4.3**（真 3D 游戏引擎，headless CI 免许可出包）。
- 人物从程序化几何换成**真实 glTF 模型**：`Soldier.glb`（49 骨骼，`Idle/Walk/Run/TPose`）、可切换的 `CesiumMan.glb`、场景里会跑动的 `Fox.glb`。
- 装备改为挂在 `BoneAttachment3D` 上的真实 3D 网格，随骨骼动画摆动。
- 新增中文 UI 字体子集 `assets/fonts/ui_zh.ttf`，避免中文显示成方块。
- CI 重写：下载 Godot 编辑器与 Android 导出模板 → 导入校验 → 导出 APK → 包名/签名/横屏/资源强校验 → 同名 Release 重建。

### 修复（CI 落地）
- 修正 Godot 4 API：`get_viewport().get_visible_rect()`、`CylinderMesh`、显式 `float()` 转换、`Control.PRESET_FULL_RECT`。
- `export_presets.cfg` 注释改用 `;`；非 Gradle 导出移除 min/target SDK 覆盖。
- CI 强校验实测通过：包名 `com.yuanbao.avatardressup`、APK 证书 SHA-256 与仓库 keystore 完全一致、模型/字体/脚本全部打进 `assets/`。
- 新增**运行时冒烟测试**：CI 用 Godot headless 实际运行主场景 90 帧，检查 `_ready` / `_process` 冒烟标记与脚本运行时错误，报错即构建失败；日志同时打印人物模型的骨骼数与动画数，证明「真 3D 模型 + 会动」不是静态占位。

### 已知限制
- 示例模型无 BlendShape，捏脸为骨骼/材质/装备级；未做真机性能实测。

## [0.1.0] - 2026-12-04 · WebView 占位原型

### 新增
- Android WebView 容器、离线 three.js 庭院、15 项捏脸滑条、8 套套装、摇杆与拍照、GitHub Actions 出包与 Release。
