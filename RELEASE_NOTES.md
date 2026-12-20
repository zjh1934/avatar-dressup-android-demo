## v0.1.0 · 多点触控输入层（v1.3.0）

**直接下载（直链永久不变）**：[avatar-dressup-demo.apk](https://github.com/zjh1934/avatar-dressup-android-demo/releases/download/v0.1.0/avatar-dressup-demo.apk)

装过上一版直接覆盖，不用卸。versionName `1.3.0`。

### 这次：多指互不打架

摇杆、转视角、功能键/换装面板、卡片各有独立 touch ID 归属：按下时一次定终身，之后拖动与抬起只看归属，不按位置重判。按住摇杆点按钮不打断移动，按钮松开不影响摇杆；摇杆只在自己的手指抬起、系统取消或面板打开/重布局时回中。UI 手指全程让给 Godot GUI，不与 `pressed` 信号双触发。

同步修掉一个基线坐标问题：`_joy_origin` 初值仍是横屏的 `(24,556)`，与竖屏 `_layout()` 的 `(24,1090)` 不一致，导致摇杆命中矩形落在屏幕中部；现在 `_ready()` 里显式同步。

CI 新增 `[MT-TEST]` 真绿断言（自检条数必须等于通过条数），函数指纹保证 87 个基线函数中只有 `_input/_ready/_open_panel/_relayout` 被改动，动画状态机、换装、人体模型与美术资源零改动。

---

## v0.1.0 · 竖屏重排 APK（9:16 单手操作）

**直接下载（直链永久不变）**：[avatar-dressup-demo.apk](https://github.com/zjh1934/avatar-dressup-android-demo/releases/download/v0.1.0/avatar-dressup-demo.apk)

装过上一版直接覆盖，不用卸。versionName `1.2.0`。

### 这次：横版 → 竖版

你说「这个工程量很大」——确实。横屏版所有 UI 都是 `1280×720` 写死的绝对像素，还和相机取景、触摸命中判定互相咬合，**一共动了 10 处**：

| # | 改动 |
|---|---|
| 1 | 方向三处：`project.godot` / `export_presets.cfg` / `DisplayServer.SCREEN_PORTRAIT` |
| 2 | 设计基准与视口 `1280×720` → **`720×1280`** |
| 3 | 顶部 HUD 改短文案 + 自动换行 + 688px toast |
| 4 | 摇杆挪到底部操作区左下 `(24, 1090)` |
| 5 | 四枚功能键改摇杆右侧并排 **125×60（自适应 110~200）**（原 82×58） |
| 6 | 编辑面板从左侧 310px 抽屉改**下半屏 696×666**，上半屏仍看得到模特 |
| 7 | 8 张卡从单行（每张 ~84px 点不准）改 **2 行 × 4 列**（158×94） |
| 8 | 相机 `5.8→4.6` + **与注视点同步下移 0.62m**，人落在上半屏不被卡片条挡 |
| 9 | 转视角区改显式矩形 `(0,100,720,820)`，不误触底部控件 |
| 10 | CI 断言全部改验竖屏 |

完整分区、决策理由与边界见 [docs/竖屏改造说明.md](docs/竖屏改造说明.md)。

### 做法：一张布局表统一发坐标

新增 `_layout()`，所有 UI 只从这里取坐标；`_relayout()` 在尺寸变化时把摇杆、按钮、面板、卡片网格、HUD、相机参数全部重算。**旋转到横屏或平板会自动降级回 v1.0 横屏布局，不会崩**——不是写死只支持一个方向。

### 验证

`tools/verify_portrait.py` 从 `main.gd` 竖屏分支正则抓真实公式，解算成 720×1280 矩形后 12 条断言全过：

```
卡片条底 1070 ≤ 摇杆顶 1090 ≤ 按钮 1110 ≤ 屏底 1280
按钮最右 704 ≤ 720 ；面板顶 512 (40%) 保留上半屏
转视角区底 820 < 卡片条顶 850（完全不重叠）
卡片 4×2 单格 158×94 ；相机 dist=4.6 shift=0.62 face=0.34
```

示意图：`tools/art_v2/竖屏布局示意图.png`（也在交付附件里）。

CI 另强校验 `orientation=1` ×2、viewport `720×1280`、运行时 `[LAYOUT] portrait 720x1280`；上一版的 8 段动画、`passed=8` 换装自检、37 骨骼 / 34 morph、肤色肤质、APK 结构校验全部保留。

### 上一版（v1.0.0）已解决的事

人能跑跳跳舞（8 段骨骼动画）、衣服贴身、脸能捏、6 档肤色 + 3 档皮肤纹理。评估结论：AnatomyForge 里的 BodyParts3D 解剖分片和 `human-base.glb` 都不能直接当主角，但其 66 骨骼标准牵出了 CC0 动作库。详见 [docs/人体模型评估与方案.md](docs/人体模型评估与方案.md)。

#
### Unity 子工程也同步了

仓库里的 `unity/` 是另一套独立验证壳，原本也锁死横屏。这轮一并改了
`BuildAndroid.cs` → `UIOrientation.Portrait`、`ThirdPersonAvatarController.cs` 的竖屏触摸分区与相机下移、
`CardWardrobeUIController.cs` 卡片栏改 2 行 4 列 `GridLayoutGroup`、`SETUP.md` 参考分辨率 720×1280。
**诚实边界**：`unity/` 的 C# 未在 Unity 内编译验证，直链 APK 仍是 Godot 工程产物。


### APK Manifest 实证（不是只看配置）

CI 用 `aapt dump xmltree` 直接读 APK 里的二进制 `AndroidManifest.xml`：

```
Manifest screenOrientation 行: ['A: android:screenOrientation(0x0101001e)=(type 0x10)0x1']
竖屏判定: OK
```

`0x1` 即 Android `ActivityInfo.SCREEN_ORIENTATION_PORTRAIT = 1`。这条断言已写进 CI 强校验，以后方向漂移会直接卡住构建。

## 边界

- 布局图是**静态计算示意**，不是真机截图；20:9 等比例会按实际 `_vw/_vh` 重算，数值略有浮动。
- 刘海屏 / 挖孔屏安全区未单独处理，顶部 HUD 从 y=8 起，极少数机型可能被状态栏压到。
- 横竖屏切换是即时重排，无过渡动画。
- 程序化动画不是动捕；人体仍是 13,380 顶点贴图级写实，不是扫描高模。
