# 变更记录

## [0.4.0] - 2026-12-04 · 写实街区 + PNG 卡片衣橱 + 正式引擎工程

### 新增
- **城市街区**：删除圆锥树庭院，改为柏油主路 / 车道线 / 斑马线 / 人行道 / 12 栋玻璃幕墙与砖墙临街建筑 / 发光商铺 / 16 根路灯 / 5 辆路边车辆 / 黄昏天空与暖雾 / 写实城市天际线背景板。贴图在 `assets/world/`。
- **PNG 人物卡 / 服装卡系统**：`assets/cards/` 8 张写实卡面（2 人物 + 6 服装），底部横向卡片栏，点卡即联动 3D 换装 / 换角色；选中高亮、横滑滚动、触摸不抢占转视角。
- **正式引擎工程骨架 `unity/`**：Unity 6 / 团结引擎 2.0 + URP，含 `AvatarCardData`、`CardWardrobeUIController`、`AvatarCustomizer`（BlendShape 捏脸 + 共享骨架模块化换装 + 本机存档）、`ThirdPersonAvatarController`、`BuildAndroid`（固定包名签名横屏出包）、`SETUP.md` 三步接入说明；卡面与中文字体已拷入 `Assets/`。
- CI 新增卡面/贴图齐全校验、冒烟日志断言 `[CARDS] loaded=8`、APK 内卡面与街区资源入包校验。

### 边界
- 街区为贴图 + 体块，非 Quixel 扫描级；卡面为 AI 概念立绘，与 3D 示例模型尚未一一对应；`unity/` C# 未在 Unity 内编译验证；Release 直链仍是 Godot 验证壳（Actions 无 Unity license）。

## [0.3.0] - 2026-12-04 · 写实真人 + 真·顶点级捏脸（Release tag 仍为 v0.1.0，直链不变）

### 新增：真正的 3D 真人
- 主角色换成 **MakeHuman CC0 参数化人体网格**：13,380 顶点 / 26,756 三角面 / 归一到 1.75 m / 程序化皮肤 PBR 贴图。
- 从 40 个官方 `.target` 形变文件烘焙出 **34 个真实 glTF morph targets**（脸 10 组 + 身体 7 组，各负向/正向）。
- 从 MakeHuman 自带 `joint-*` helper 立方体中心生成 **23 根骨骼 + 线性混合蒙皮**，Godot 代码驱动 Idle / Walk / Run（摆臂、迈腿、屈膝、呼吸）。
- 新增 `tools/build_human_glb.py` 离线生成器与 `tools/makehuman_data/`（base.obj + 40 个 CC0 target），CI 可复现。
- `human_meta.json` 记录顶点/三角面/morph 名/骨骼名，CI 导入阶段强校验。

### 变更
- 捏脸从「骨骼缩放 + 材质变色」改成 **`MeshInstance3D.set_blend_shape_value` 真实顶点位移**：17 个双向滑条，中点中性，左右各驱动一个 morph。
- 打开「捏脸」面板自动切**正面脸部特写相机**；关闭恢复第三人称。
- 头发壳 + 双眼球作为挂在 `head` 骨骼上的可拆配件（MakeHuman hair/eyes proxy 的极简替身），主体网格不变。
- 「角色」按钮循环：写实真人（默认）→ CesiumMan → Soldier → 回写实真人。
- 换装套装改为装备配色 + 4 个槽位组合，不再给皮肤整体染色。
- HUD 版本与说明改为写实真人版；README / Release Notes / 模型来源文档重写。

### 调研与借鉴（写进 assets/models/README.md）
- MakeHuman `.target` 稀疏位移格式与 joint cube 关节中心；Godot 官方论坛 blend shape 滑条用法；glTF 2.0 morph/skin 规范；MPFB+Godot 开源捏人器「一参数两形态」思路。
- 查过但未采用：three.js `facecap.glb`（写实扫描脸 + 52 ARKit blendshapes），因 `EXT_meshopt_compression` + KTX2 贴图 Godot 4.3 无法直接导入；Ready Player Me 免费档为 CC BY-NC 非商用且依赖在线服务；MetaHuman / CC5 需桌面工具与账号，无法在 CI 自动出包。

### CI
- 导入阶段增加 `human_meta.json` 断言（顶点数、三角面数、morph ≥30、骨骼 ≥20）。
- 冒烟测试新增断言：日志必须含 `[SMOKE] _ready ok: ... morphs=[1-9]...` 与 `[SMOKE] blend_shape_value called OK`，否则「捏脸不是真的」直接标红。

### 已知限制
- 参数化真实人体，非照片扫描级数字人；皮肤贴图程序化生成；未做真机性能实测。

## [0.2.0] - 2026-12-04 · 游戏引擎版

### 修复
- 覆盖安装：固定 `package/unique_name="com.yuanbao.avatardressup"`，`android/debug.keystore` 入库，CI 用 `aapt`/`apksigner` 强校验包名与证书 SHA-256。
- 横屏：`project.godot` 1280×720 + `orientation=0`，运行时 `DisplayServer.screen_set_orientation`，导出预设双重锁定。

### 变更
- WebView + three.js → **Godot 4.3**；人物换成带骨骼动画的 glTF 模型；装备挂 `BoneAttachment3D`；中文 UI 字体子集；CI 重写为 Godot headless 出包。

## [0.1.0] - 2026-12-04 · WebView 占位原型

### 新增
- Android WebView 容器、离线 three.js 庭院、捏脸滑条、换装、摇杆、拍照、GitHub Actions 出包与 Release。
