# 变更记录

## [1.2.0] - 2026-12-20 · 角色动画状态衔接

只做待机 / 走路 / 跑步 / 跳跃 / 三段舞蹈的切换理顺；**不加新美术资源、不换人体模型**，`assets/` 零改动。详见 [docs/动画状态衔接说明.md](docs/动画状态衔接说明.md)。

- **唯一播放入口 `_anim_enter`**：进入新状态 `_anim.stop()` 再 `_anim.play(clip, 0.18)`；同状态早退防每帧重播。删掉 `_process` 里两套重复的 `_anim.play` 分支和 `_manual_anim`/`_last_anim`
- **摇杆速度切走跑**：`_move.length()` 归一化幅度驱动 `Idle/Walk/Run`，四阈值滞回 `WALK_ENTER=0.12 / WALK_EXIT=0.10 / RUN_ENTER=0.75 / RUN_EXIT=0.62`，防边界抖动反复 stop→play；`_boost` 作为强制跑步档，位移速度与动画档对齐
- **跳跃 / 三段舞蹈回归基础**：导入时这 4 段改 `LOOP_NONE`（原来除 Jump 外全循环，舞蹈永远不结束）；`_tick_anim_state` 检测 `not is_playing()` 后按**实时摇杆**重算 `_clip_of(_loco_state())`，摇杆还推着就回 Walk/Run 而非无脑 Idle
- **UI 按钮与触摸不冲突**：新增 `_ui_blocks_input` / `_clear_touch_indices`；`_input` 首判「已打开面板 + 四枚功能键 global rect」直接 return 且不设 handled 让 GUI 发 pressed，游戏侧消费才 `set_input_as_handled`；面板打开清未结束手势，drag 落 UI 区不更新摇杆/视角；所有 UI 回调只改状态变量不碰 `AnimationPlayer`
- **`tools/verify_anim_fsm.py`**：正则抓真实常量/函数体做 39 条静态断言，并用真实阈值复现 13 条滞回切换表 + 单调性 + 3 组 resume
- **运行时 `_self_test_anim_fsm`**：23 条断言（含摇杆 0.35 跳完回 Walk / 0.90 跳完舞回 Run），跑完复位 Idle
- **CI**：接入静态校验 + 冒烟 4 条断言（自检全过 / 复位 / 有 finished / `resume=(Walk|Run)`）
- versionName `1.2.0`；Release tag `v0.1.0` 直链不变

## [1.1.0] - 2026-12-07 · 竖屏重排（9:16 单手操作）

用户要求把横版改成竖版，并指出「工程量很大」。确实是：横屏版所有 UI 都是 `1280×720` 写死的绝对像素，与相机取景、触摸命中互相咬合，共动 10 处。详见 [docs/竖屏改造说明.md](docs/竖屏改造说明.md)。

### 落地
- **方向三处**：`project.godot` `window/handheld/orientation=1`、`export_presets.cfg` `screen/orientation=1`、`main.gd` `DisplayServer.SCREEN_PORTRAIT`；视口基准 `720×1280`
- **新增 `_layout()` 统一布局表**：所有 UI 坐标一处发，`_relayout()` 旋转时全量重算；横屏设备自动降级回 v1.0 布局，不崩
- **HUD**：短文案 + `autowrap` + 688px toast；FPS/状态栏自适应
- **摇杆** `(24, _vh-190)`；**四枚功能键** 摇杆右侧并排 125×60（自适应 110~200）（原 82×58）
- **编辑面板**：左侧 310px 抽屉改下半屏 696×666，上半屏 40% 仍看得到模特；捏脸特写正好配 `_portrait`
- **卡片条**：单行 8 张（每张 ~84px 点不准）改 **2 行 × 4 列 `GridContainer`**（158×94）；`_card_index_at()` 改二维命中并排除格间空隙
- **相机**：`cam_dist 5.8→4.6`，相机与注视点**同步下移 0.62m**（纯平移、零透视畸变）让人落在上半屏；捏脸特写单独 `face_shift=0.34`
- **触摸分区**：`x>42%屏宽` 改显式 `look_zone(0,100,720,820)`，不误触底部控件；面板打开时禁转视角
- **`tools/verify_portrait.py`**：从 `main.gd` 正则抓真实布局公式，解算矩形后 12 条不重叠/不越界断言，输出 `tools/art_v2/竖屏布局示意图.png`
- **CI**：方向/视口强校验、`[LAYOUT] portrait 720x1280` 运行时断言，原 8 动画 / 换装 passed=8 / APK 结构校验全部保留
- 版本号 `1.1.0`；Release tag 仍 `v0.1.0`（直链不变，覆盖安装）

### 边界
布局图是静态计算示意非真机截图；20:9 等比例会按实际 `_vw/_vh` 重算；刘海屏安全区未单独处理；横竖屏切换无动画。

## [1.0.0] - 2026-12-07 · 直接接入 5 个开源项目内核

### 背景
用户重新翻了一轮 GitHub，给出 10 个仓库，要求「能用的东西直接拿过来用上」，不再接受只在清单里列。本轮把可读源码拉下来逐行读，把设计/代码真的合进工程。

### 拉下来读过的源码（38 个文件，GitHub API contents）
- `umasteeringgroup/UMA` (MIT)：NewDNASystem.md、DNACreationGuide.md、BlendshapeTransfer.md、DynamicCharacterAvatar.md、SlotDataAsset.md、OverlayDataAsset.md、WardrobeRecipeEditor.md、DNA.cs、DNAEvaluator.cs
- `FriendFactory/frever-open-unity-client` (MIT)：DNASlidersGroupingSettings.cs、UMACharacterEditor.cs、AvatarHelper.cs、WardrobeItem.cs、WardrobeCategoryData.cs、ClothesCabinet.cs
- `TienQuangPP/angelica-wardrobe` (代码 MIT)：face_morph.py、body_shape.py、build_sets.py、build_wardrobe.py、skinning.py、FORMATS.md
- `huailiang/knead_proj` (MIT)：FaceMakeupShader.shader、BonesControl.cs、TextureToRT.cs
- `xieliujian/UnityDemo_Avatar2`：Main.cs、Character.cs、FaceDecal.cs、Face.shader、README.md
- `MetaXR/TomeAJerry`：CameraFollow.cs、MaoController.cs；`Pritom11556/GWP`：thermal_rules.json；`136512892/AvatarClothes`：Example.cs、AvatarOutlookDataConfig.cs

### 新增：统一角色规范 `assets/config/avatar_schema.json`（v3）
`tools/build_avatar_schema.py` 合成 46 项捏脸滑条（17 组 morph + 29 项脸部骨骼，沿用 angelica 的命名与 `s = 1+(v-128)/128*factor`）、8 组体型骨骼、5 部位妆容、14 个 Frever 分类槽位、4 档画质 + 温控规则、8 套套装目录。Godot 与 Unity 读同一份 JSON。

### 新增：14 根脸部骨骼，人体 GLB 从 23 → 37 骨骼
`build_human_glb.py` 按头部实测空间坐标新增 forehead / brow_l/r / eye_l/r / nose_bridge / nose_tip / cheek_l/r / jaw / mouth / chin / ear_l/r，把 3,988 个面部正面顶点权重改派给它们（knead_proj 的「捏脸骨骼与动画骨骼分离」原则）。34 个 morph 与 23 根身体骨骼动画完全保留。

### 新增：五部位妆容 RT 合成
`build_makeup.py` 画眉妆/眼影/瞳色/唇齿/面纹 5 张 RGBA；`main.gd::_apply_makeup()` 在 CPU 复刻 knead_proj `FaceMakeupShader.shader` 的 RGB→HSV、色相 ×(0.5+h)、饱和度 × 浓淡、`LayerLinearLight = saturate(B+2A-1)`。

### 新增：衣服跟着体型变
`main.gd::_warp_atlas_by_body()` 按 8 组体型系数对 atlas 的躯干/腿/手臂 v 带做水平重采样，CPU 版复刻 UMA 的 BlendshapeTransfer。拖体型滑条时衣服同步变形，不再穿帮。

### 新增：14 槽 + 画质分档
`cards.json` / `build_cards.py` / `build_atlas.py` / UI 全链路从 10 槽升到 14 槽（Frever 服装包分类）；4 档画质（GWP 温控 + waifu-world 四档）写入 schema，`main.gd::_apply_quality()` 控制 FPS 上限 / 阴影 / 雾。

### 新增：Unity 侧可直接用的 5 个文件
`FaceMakeup_URP.shader`（knead_proj 改 URP HLSL）、`FaceDecal.cs`（UnityDemo_Avatar2 的 TransformUV 矩阵）、`AvatarPartSwap.cs`（ChangePart 共享骨架）、`AvatarSchema.cs`（读同一份规范）、`QualityTiers.cs`（四档 + 自动降档）。C# 未在 Unity 内编译验证（沙盒无 Unity）。

### CI 实证（全绿）
`[SCHEMA] v3 face=46 body=8 makeup=5 slots=14 tiers=4` · `[SMOKE] bones=37 morphs=34 cards=8` · `[BONE]` · `[BODY]` · `[MAKEUP]` · `[ATLAS] compose ok ... slots=14` · APK 内 `config: 7` · `APK 结构校验: OK`。

### 边界
写实角色模型/贴图仍带版权，开源圈只放系统与骨架——本轮把系统层补齐了，但**写实高模、布料物理、扫描级城市资产仍需自有或授权**。`unity/` C# 未编译验证；CI 只证明引擎启动跑帧与数据链路，真机帧率仍待实测。

## [0.6.0] - 2026-12-05 · 删除方块人：贴身写实服装 + 写实城市贴图

### 修复（用户截图：「这不还是我的世界吗」）
- **删除全部几何体装备**：上衣 `BoxMesh`、帽子 `CylinderMesh`、鞋 `BoxMesh`、发壳/眼球 `SphereMesh` 全部停用（`_build_attachments` / `_build_head_props` 改为 `pass`）。此前这些大方块扣在真人网格外面，把人盖成红色方盒子。
- 人物不再是黑剪影：发壳整球删除，脸改由 AI 生成的写实立绘画进头部 UV。

### 新增
- **贴身写实服装 atlas × 8**：`tools/build_atlas.py` 用 AI 生图裁脸 + 代码画布料（斜纹/针织/皮革/牛仔/呢料、织纹、褶皱、领口、门襟、纽扣、口袋、裤中缝、皮革鞋高光、配件）生成 1024×1024 图，贴在真人网格圆柱 UV 上。人体曲线、34 morph 捏脸、23 骨骼动画全部保留。
- **人体 UV 重约定**：`build_human_glb.py` 改为 `v = 1 - y/1.75`（头顶 0 / 脚底 1），与 atlas 严格对齐；CI 断言该约定不被改坏。
- **运行时 atlas 合成** `_compose_look_texture()`：把 atlas 存成 `.bin`（Godot 不导入未知扩展名，`include_filter` 可原样打进 APK），运行时 `FileAccess` + `Image.load_png_from_buffer()` 读原始 PNG 字节，绕开 VRAM 压缩纹理 `get_image()` 返回 null→ 服装卡头部 UV 沿用人物卡写实脸 → 按 10 部位状态与 7 项外观细项 `fill_rect` 叠加 → `blend_rect` → `ImageTexture`。
- **写实城市贴图**：`tools/build_world_art.py` 用 AI 生图（黄昏街景天际线、红砖/玻璃幕墙立面，去水印）+ 代码画（柏油骨料裂纹湿反光、混凝土板缝）替换纯色体块贴图。
- **卡面升级**：2 张人物卡换成与 atlas 同源的写实立绘。
- `assets/art/`（8 份 `atlas_*.bin` + README）、`tools/art_output/`（PNG 源 + 拼版预览）、`assets/world/README.md` 重写、`export_presets.cfg` include_filter 加入 atlas 原图。
- `unity/`：同步 8 张 atlas 到 `StreamingAssets/Atlases/`，新增 `AvatarCustomizer.ApplyCardWithAtlas()`，`CardWardrobeUIController` 改为调用该接口，`AvatarCustomizer.ApplyCard` 去掉整体染色。
- CI 新增：8 份 atlas(.bin) PNG 头校验、UV 约定一致性检查、`[ATLAS] compose ok` 运行时断言、APK 内 8 份 atlas(.bin) 进包校验。

### 查证
- Quixel Megascans 自 2026-11-05 起在 Fab 全库约 23,000 件扫描资产永久免费，Fab Standard License 允许任何引擎商用与 AI 训练；Poly Haven 全站 CC0 且有公开 API。当前沙盒出站策略拦了下载域名，正式工程按 `unity/README.md` 接入。

### 边界
- 衣服是贴图不是独立布料网格，无布料物理；建筑仍是 BoxMesh + 立面贴图；人体是 MakeHuman 参数化网格。仍不是 I 社 / GTA 画质。

## [0.5.0] - 2026-12-04 · I 社式 PNG 数据卡：点卡重建整个人

### 修复（上一版卡片点了没用）
- 卡片点击改为**坐标直接命中** `_card_index_at()`，不再依赖 Button 信号，安卓触摸必达；命中后有高亮边框、toast、状态栏三重反馈。
- `_apply_look()` 一次重建肤色 / 发色 / 瞳色 / 妆容 / 上衣 / 下装 / 鞋 / 材质光泽 / 10 个部位，点卡整个人明显换样；此前只改小挂件颜色，视觉上等于没变。
- 加跟随相机的正面补光，发壳缩小只盖头顶露出脸，眼球可换瞳色、加腮红，人物不再是黑剪影 / 头是个球。

### 新增
- **PNG 内嵌数据卡**：8 张卡改用合法 PNG 的 `tEXt:avatarcard` 块存完整角色数据（17 组 morph 权重、肤色发色瞳色、妆容、10 部位、上下装/鞋颜色、光泽）。`tools/build_cards.py` 生成/校验，`assets/cards/cards.json` 明文镜像兜底（适配导出 APK 后 PNG 被引擎重映射）。
- **人物卡 / 服装卡语义分离**：人物卡连脸型体型重建；服装卡只换搭配保留脸型（对应 I 社 `UserData/chara` 与 `UserData/coordinate`）。
- **捏人换装做扎实**：17 组双向滑条按脸型/五官/身体分组 → 34 个真实 morph；7 项外观细项（肤色/发色/瞳色/腮红/口红/眼影/光泽）；10 个部位独立「无/轻装/重装」且全部挂在共享骨架；随机捏人、重置、保存当前角色为卡（`user://cards/`）。
- `unity/` 新增 `AvatarCardCodec.cs`（读 PNG tEXt）、重写 `CardWardrobeUIController.cs`、给 `AvatarCustomizer.cs` 加 `ApplyCard()`、扩展 `AvatarCardData.cs`；卡面与 `cards.json` 同步到 `StreamingAssets/Cards/`。
- CI 新增 `build_cards.py --verify` 与冒烟断言 `[CARD] id=char_male`、`[CARD] activated=0`。

### 边界
- 捏脸项数量、模型精度、服装资产量仍远低于 I 社；卡面与 3D 模型尚未一一对应。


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
