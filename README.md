# 写实捏人换装 · 贴身写实服装版（Android）

[![构建 APK 并发布 Release](https://github.com/zjh1934/avatar-dressup-android-demo/actions/workflows/build-apk.yml/badge.svg)](https://github.com/zjh1934/avatar-dressup-android-demo/actions/workflows/build-apk.yml)
![真人](https://img.shields.io/badge/写实真人-34%20morphs-478CBF)
![衣服](https://img.shields.io/badge/14%20槽%20%2F%20衣服跟体型变-orange)
![数据卡](https://img.shields.io/badge/PNG%20内嵌角色数据-v3%20%2F%208%20张-blue)
![世界](https://img.shields.io/badge/写实城市贴图-生图%2B代码画-green)

**上一版那个红色方盒子必须认：我把上衣做成 `BoxMesh`、帽子做成 `CylinderMesh`、鞋做成 `BoxMesh` 扣在真人网格外面，人直接被盖成一个方块，加上城市全是纯色体块 —— 那确实是「我的世界」，不是换装游戏。**

这一版把整条思路翻掉：**衣服不再用几何体拼，改成贴在真人网格表面的写实贴图（atlas）**，人体曲线、34 个 morph 顶点捏脸、23 骨骼蒙皮动画一个不丢，方块全部删除。世界也换成生图 + 代码画的写实街景、砖墙玻璃幕墙、柏油路面。

## v1.0.0：直接接入 5 个开源项目的内核

> 前几版被你说「这不还是我的世界吗」「太简陋」。这轮不再列清单，把 10 个仓库里的可读源码拉下来逐行读（38 个文件），把能用的合进工程，CI 跑通。

| 来源 | 搬了什么 | 落地 |
|---|---|---|
| **UMA** (MIT) | DNA / Wardrobe Recipe / **BlendshapeTransfer** | `avatar_schema.json`、`_warp_atlas_by_body()` —— 拖体型滑条，衣服同步变形 |
| **Frever Open** (MIT) | 滑条分组、**14 类衣柜** | 14 槽全链路（cards.json / atlas / UI / Unity） |
| **angelica-wardrobe** (代码 MIT) | `face_morph.py` 40+ 项捏脸命名与 `slider_scale`、`body_shape.py` 8 组体型骨骼 | **46 项捏脸滑条**、8 组体型、8 套目录 |
| **knead_proj** (MIT) | `FaceMakeupShader.shader` 五部位 HSB / `LayerLinearLight`、`BonesControl.cs` | 5 张妆容贴图 + 运行时 HSB 合成 + **14 根新增脸部骨骼** |
| **UnityDemo_Avatar2** | `Character.ChangePart` 共享骨架、`FaceDecal.TransformUV` | Unity `AvatarPartSwap.cs` / `FaceDecal.cs` / `FaceMakeup_URP.shader` |
| **GWP + waifu-world** | `thermal_rules.json` 温控、四档画质 | `QualityTiers.cs` / `_apply_quality()` |
| **TomeAJerry** | 摇杆与第三人称相机 | 沿用控制结构 |

**人体 GLB 从 23 → 37 骨骼**：新增 forehead / brow_l/r / eye_l/r / nose_bridge / nose_tip / cheek_l/r / jaw / mouth / chin / ear_l/r，3,988 个面部正面顶点权重改派给它们。34 个 morph 与身体走跑动画完全保留。捏脸面板分「基础」17 组 morph 与「进阶」46 项骨骼级（6 个分组）。

**妆容从 3 个色块 → 5 部位 RT 合成**：眉妆 / 眼影 / 瞳色 / 唇齿 / 面纹各有贴图与色相/饱和度/浓淡，按 knead_proj 的 HSV + LinearLight 公式叠到脸部 UV。

**统一规范** `assets/config/avatar_schema.json`（v3）：46 滑条 / 8 体型 / 5 妆容 / 14 槽 / 4 画质 / 8 套装，Godot 与 Unity 读同一份。详见 [assets/config/README.md](assets/config/README.md)。

**CI 实证**：`[SCHEMA] v3 face=46 bone=14 body=8 makeup=5 slots=14` · `[SMOKE] bones=37 morphs=34 cards=8` · `[BONE]` · `[BODY]` · `[MAKEUP]` · `[ATLAS] compose ok slots=14` · `APK 内 config: 7` · `APK 结构校验: OK`。

`unity/` 新增 5 个可直接用的文件，见 [unity/README.md](unity/README.md)。**写实角色模型/贴图带版权，开源圈只放系统与骨架**——系统层这轮补齐了，写实高模、布料物理、扫描级城市资产仍需自有或授权。


## v1.0.0：美术打磨（这轮只管画面）

> 「缝合怪，你也没有打磨呀」——上一版 atlas 是「小照片脸 + 纯色矩形 + 噪声条纹」。这轮把三条美术资源路径全部用上，并且自己逐张看过结果。

| 路径 | 实际做了什么 |
|---|---|
| **生图工具** | 统一 prompt 先出一张写实定妆母版，再以它作图生图基准生成 8 张换人/换装照，9 张构图、光影、色调完全一致；另出 1 张 16:9 黄昏城市背景板 |
| **网上 CC0** | `zuujis-cc0/polyhaven-textures-*`（Poly Haven 原始资源，CC0 可商用免署名）下载 27 张 1K PBR：牛仔/棉/呢料/缎面/皮革/格纹/泰迪绒/沥青/砖/混凝土 |
| **代码画** | 统一 LUT（暗冷亮暖 + 降饱和 + 胶片颗粒）、soft-light 织纹回叠、轻量结构线、OpenCV 去水印与抠人、羽化融合、暗角 |

**结果**：8 张 atlas 从色块换成「整张写实人物连续展开 + CC0 织纹」；8 张卡面换成统一风格定妆照（PNG 仍内嵌完整角色数据）；世界贴图换成生图街景 + CC0 地面/立面。自查过程中修掉了镜像双头、对称接缝、横贯色带、平铺重复图案、抠图黑块、头部方框。

完整来源与许可见 [assets/art/README.md](assets/art/README.md)，新旧对照见 [tools/art_v2/美术打磨对照.png](tools/art_v2/美术打磨对照.png)。

**边界**：这些是 UV 贴图与卡面，不是写实高模；人体仍是 13,380 顶点参数化网格，写实高模 / 布料物理 / 扫描级建筑仍需自有或授权资产。


## v1.0.0：修「衣服换不上」

> 上一版把整张竖版定妆照**居中**铺进 atlas，但人体是圆柱 UV，正面 = `u=0.75` → `x=768`。人像被卷到背面，玩家正面只看到一块底色，所以点卡片、切部位都没变化。

- atlas 按圆柱 UV 重画成四条绕身横带，正面特写精确放在 x=600–936（中心 768）
- 8 套各用不同 CC0 布料 + 三色 + soft-light 染色 + 款式结构件，正面窗口最小两两差异 **9.98**（阈值 8）
- 14 槽叠色提到主体 0.20 / 配件 0.42，UV 改成正面窗口；妆容槽交给五部位 HSB
- 头部改发色→肤色渐变 + 椭圆羽化贴脸；带间加垂直羽化删横硬线
- `tools/verify_outfit.py` + 启动 `_self_test_outfit()`，CI 断言 `[OUTFIT-TEST] passed=8`

自查图 [tools/art_v2/换装验证.png](tools/art_v2/换装验证.png)。


## v1.2.0：角色动画状态衔接

只理顺待机 / 走路 / 跑步 / 跳跃 / 三段舞蹈的切换；**不加新美术资源、不换人体模型**。详见 [docs/动画状态衔接说明.md](docs/动画状态衔接说明.md)。

- **唯一入口 `_anim_enter`**：先 `_anim.stop()` 再 `_anim.play(clip, 0.18)`，删掉 `_process` 里两套重复播放分支
- **摇杆幅度切走跑**：`Idle/Walk/Run` 三档 + 四阈值滞回（0.12/0.10/0.75/0.62），边界抖动不再反复重播
- **跳跃 / 三段舞蹈播一次就回归**：导入时改 `LOOP_NONE`，结束后按**实时摇杆**回到对应的待机/走路/跑步
- **UI 按钮与触摸不冲突**：`_ui_blocks_input` 让位给 GUI，`_input` 只在游戏侧消费后 `set_input_as_handled`；面板打开清手势
- `tools/verify_anim_fsm.py` 39 条静态断言 + 13 条切换表；运行时 `_self_test_anim_fsm` 23 条；CI 冒烟 4 条

## v1.1.0：竖屏重排（9:16 单手操作）

> 用户要求「把横版改成竖版」。这不是改一个 `orientation`：横屏版所有 UI 都是 `1280×720` 写死的绝对像素，与相机取景、触摸命中互相咬合，**共动 10 处**。

- **方向三处**改竖屏：`project.godot` / `export_presets.cfg` / `DisplayServer.SCREEN_PORTRAIT`，设计基准与视口改 `720×1280`
- 新增 **`_layout()` 统一布局表**，所有 UI 坐标一处发；`_relayout()` 旋转时全量重算，**横屏设备自动降级回旧布局不崩**
- HUD 短文案 + 自动换行；摇杆挪到底部左下；**四枚功能键**改摇杆右侧并排 125×60（自适应 110~200）；**编辑面板**改下半屏抽屉（上半屏 40% 仍看得到模特）
- **8 张卡改 2 行 × 4 列**（158×94，原来单行每张才 ~84px 点不准），命中逻辑改二维
- **相机与注视点同步下移 0.62m**（纯平移零畸变）+ 距离 5.8→4.6，让人落在上半屏不被卡片条挡；捏脸特写单独 0.34
- 触摸转视角改显式 `look_zone(0,100,720,820)`，不误触底部控件
- `tools/verify_portrait.py` 从 `main.gd` 正则抓真实公式，12 条矩形不重叠断言 + 输出 [竖屏布局示意图](tools/art_v2/竖屏布局示意图.png)

完整分区、决策理由与边界见 [docs/竖屏改造说明.md](docs/竖屏改造说明.md)。

## v1.0.0：人体基座（能跑跳跳舞 / 捏脸 / 肤色肤质）

> 「医学解剖仓库里的人体模型能不能拿来用？」——我把 `AnatomyForge` 拉下来逐个拆了。**两套都不能直接当主角**：`body-*.bin` 是 2,234 个静态器官网格（CC BY 4.0，56.8 MB，无骨骼无 UV），`human-base.glb` 是 7,399 顶点低模 mannequin（0 动画 0 morph）。但它的 **66 骨骼 UE4 Mannequin 标准**牵出了 Mesh2Motion / KinemIQ 的 250+ 个 **CC0** 同骨架动作。

- 保留 13,380 顶点写实网格 / 34 morph / 14 脸骨 / 圆柱 UV / 8 套 atlas 全部不动，往 GLB **追加 8 段骨骼动画**（待机/走/跑/冲刺/跳/三段舞蹈，349 帧），真人从 `_drive_rig()` 正弦摆动切到 **AnimationPlayer**
- 动画通道只写 23 根身体骨骼，**脸骨完全不参与**，捏脸与动画互不干扰
- **6 档肤色 + 3 档皮肤纹理**（毛孔/雀斑/细纹）预渲染成图层图集，运行时 `blend_rect` 叠加，Android 不卡
- `tools/rig_map.json` 留 66 骨骼 ↔ 37 骨骼映射与四元数重定向公式，将来接真 CC0 动捕只需一个 retarget 脚本
- `tools/verify_rig.py` 做 **FK 正运动学**逐帧验证，输出 8×4 火柴人关键帧自查图

完整评估与三条升级路线（现状增强 / 66 骨骼重绑 / UMA·Frever 高模生态）见 [docs/人体模型评估与方案.md](docs/人体模型评估与方案.md)。

**边界**：程序化动画不是动捕；仍是贴图级写实而非扫描高模；肤色是图层叠色不是 SSS shader。


## 直接下载安装

**APK 直链（永久不变）**

`https://github.com/zjh1934/avatar-dressup-android-demo/releases/download/v0.1.0/avatar-dressup-demo.apk`

[Release 页](https://github.com/zjh1934/avatar-dressup-android-demo/releases/tag/v0.1.0) · [CI 构建记录](https://github.com/zjh1934/avatar-dressup-android-demo/actions)

安卓 5.0+ / arm64，自动竖屏，无联网、无登录、无 Google Play。

> **只卸载这一次**：最早期 WebView 竖屏原型是 CI 临时签名，装过它要先卸一次；从引擎版起每次出包直接覆盖安装。

## 这一轮到底改了什么

| 你截图里看到的 | 根因 | 现在 |
|---|---|---|
| 人是个红色方盒子 | 上衣 `BoxMesh(0.62,0.66,0.34)` 扣在身上把真人盖住 | 上衣/裤子/鞋/帽子全删，改成贴在人体表面的写实 atlas |
| 帽子是圆柱、鞋是白方块 | `CylinderMesh` / `BoxMesh` 装备 | 帽子、眼镜、披风、手套、手持由 atlas 的 UV 区域绘制 |
| 头是个球、脸看不见 | `SphereMesh` 发壳整球盖脸 | 发壳/眼球球壳删除，脸来自 AI 生成的写实立绘，直接画进头部 UV |
| 城市是纯色体块 | 程序化纯色 + 噪声贴图 | 写实街景天际线、红砖/玻璃幕墙立面、带骨料裂纹的柏油路、混凝土人行道 |
| 越堆部位越像 MC | 用几何体假装衣服 | 换装 = 换贴图，永不穿模、永不方块 |

### 贴身 atlas 怎么工作

`build_human_glb.py` 把人体按圆柱展开成 UV：

```
u = 0.5 + atan2(z, x) / 2π     正面(+Z)=0.75  背面(-Z)=0.25  右侧=0.5  左侧=0/1
v = 1 - y / 1.75               头顶=0  脚底=1
```

`build_atlas.py` 按这个 UV 画一张 1024×1024 的「穿好衣服的人」：

- **头部区**：AI 生成的写实人脸裁出来贴在正面（u≈0.75），侧后方是代码画的头发
- **躯干/腿/脚**：6 种布料（斜纹 / 针织 / 皮革 / 牛仔 / 呢料）— 织纹、褶皱、颗粒、领口 V 形、门襟、纽扣、口袋、裤中缝、皮革鞋高光
- **配件**：按 PNG 卡里的 10 个部位状态画帽子、眼镜、披风、手套、手持、吊坠
- **全局**：按 u 做圆柱体积明暗，正面亮侧面暗

运行时 `_compose_look_texture()` 读原始 PNG 字节 → 按当前卡的 10 部位状态与 7 项外观细项叠加半透明层 → `ImageTexture` 赋给人体材质。**点服装卡只换衣服、头部 UV 沿用人物卡的写实脸**，对应 I 社 `coordinate` 卡语义。

> 用原始 PNG 字节（`FileAccess` + `Image.load_png_from_buffer`）而不是 `Texture2D.get_image()`，是因为 Android 上纹理常被压成 VRAM 格式，后者会返回 null；`include_filter` 已把 `assets/art/atlas_*.bin` 原样打进 APK。

## 捏人换装（保留并做扎实的部分）

- **17 组双向滑条 → 34 个真实 glTF morph targets**（脸宽、脸颊、年龄感、颧骨、下颌、下巴长、鼻高、鼻宽、眼大小、嘴宽、肩宽、腰围、腿长、臀围、胸围、肌肉、腹部），按 **脸型 / 五官 / 身体** 分组
- **7 项外观细项**：肤色、发色、瞳色、腮红、口红、眼影、材质光泽 —— 作用在正面脸部 UV 区
- **10 个部位独立换装**：发型 / 帽子 / 上衣 / 下装 / 鞋 / 手套 / 眼镜 / 饰品 / 披风 / 手持，各「无 / 轻装 / 重装」，叠加层贴合人体
- **PNG 内嵌数据卡**：每张卡是合法 PNG + `tEXt:avatarcard`（17 morph 权重、肤色发色瞳色、妆容、10 部位、上下装/鞋颜色、光泽）。人物卡连脸型重建；服装卡只换搭配
- **Chara Maker 式操作**：随机捏人、重置为中性、保存当前角色为卡（`user://cards/`，数据只留本机）
- 点卡有选中框 + toast + 状态栏三重反馈；打开捏脸自动切正面特写

右下「角色」键循环四个编辑页签：捏脸 → 妆容 → 部位 → 卡片。

## 美术资源从哪来

用户点名的几条路，能通的都用上了：

| 来源 | 用途 | 文件 |
|---|---|---|
| **AI 生图** | 写实城市黄昏街景、红砖/玻璃立面、男女写实全身立绘 | `tools/art_source/`，4 张 |
| **代码画图** | 布料织纹/褶皱/纽扣、皮肤毛孔、柏油骨料裂纹、混凝土板缝、atlas 合成 | `tools/build_atlas.py`、`tools/build_world_art.py` |
| **网上 CC0 资产** | 已查证可商用入口，写进正式工程接入位 | 见下 |

查证结论（2026-11-05 起）：Quixel Megascans 全库约 23,000 个扫描资产在 Fab **永久免费**，Fab Standard License 允许任何引擎商用、可用于 AI 训练，含约 2,700 个建筑与 11,000 套 PBR 材质。[citation:3][citation:6][citation:9] Poly Haven 全站 CC0、有公开 API 可直接下 glTF / 1K–16K 贴图与 HDRI；Mixamo / Quaternius / The Base Mesh 提供可商用骨骼人模。[citation:4][citation:1][citation:5] **当前沙盒出站策略拦了这些站点的下载域名，所以本轮没能直接拉 3D 高模进包**，正式工程按 [unity/README.md](unity/README.md) 接入即可。

## 正式引擎工程

| 轨道 | 位置 | 作用 |
|---|---|---|
| 验证壳 | 根目录 Godot 4.3 | CI 无人值守出包，保证 Release 直链永远有能装的 APK |
| **正式工程** | [`unity/`](unity/README.md) | **Unity 6 / 团结引擎 2.0 + URP** |

`unity/` 已给出 `AvatarCardCodec`（读 PNG 内嵌数据）、`CardWardrobeUIController`、`AvatarCustomizer.ApplyCard`（含贴身 atlas 接入）、`ThirdPersonAvatarController`、`BuildAndroid`、[SETUP.md](unity/SETUP.md) 三步接入。

> **为什么直链上不是 Unity 包**：GitHub Actions 公共 runner 没有 Unity / 团结引擎 license 激活文件，无人值守跑不了 Android 构建。Unity 包按 SETUP.md 在本机出；包名一致、同一把签名钥匙时可互相覆盖安装。

## 「能跑起来」的证据

CI 每次都做：

1. `tools/build_cards.py --verify`：纯 stdlib 遍历 PNG chunk，确认 8 张卡的内嵌数据都能还原
2. 8 张贴身 atlas 的 PNG 头校验（1024×1024、RGB）+ 人体 UV 约定一致性检查
3. Godot headless 导入校验：真人网格 13,380 顶点 / 34 morph / 23 骨骼
4. **运行时冒烟**：主场景跑 90 帧，断言 `morphs=34`、`set_blend_shape_value called OK`、`[CARDS] loaded=8`、`[CARD] id=char_male`、`[CARD] activated=0`、**`[ATLAS] compose ok`**（贴身服装真的合成成功，方块人没回来）
5. 导出 APK → `aapt` 校验包名 `com.yuanbao.avatardressup`、`apksigner` 比对证书 SHA-256、卡面纹理 `.ctex`、8 份 atlas(.bin) 原图、街区贴图都进包
6. 重建同名 `v0.1.0` Release，直链不变

## 目录

```
.
├── assets/
│   ├── models/          # HumanRealistic.glb（34 morph / 23 骨骼）+ 元数据
│   ├── art/             # ★ 8 份贴身写实服装 atlas（.bin = PNG 字节）+ README
│   ├── cards/           # 8 张 PNG 数据卡 + cards.json 明文镜像
│   ├── world/           # ★ 写实街景 / 红砖 / 玻璃幕墙 / 柏油 / 人行道
│   └── fonts/ui_zh.ttf
├── tools/
│   ├── build_human_glb.py   # 人体 GLB + 圆柱 UV
│   ├── build_atlas.py       # ★ 生图裁脸 + 代码画布料 → 8 张 atlas
│   ├── build_world_art.py   # ★ 生图 + 代码画 → 5 张世界贴图
│   ├── build_cards.py       # PNG 内嵌角色数据卡生成/校验
│   ├── art_source/          # AI 生图原始素材（不进 APK）
│   ├── art_output/          # atlas PNG 源图 + 拼版预览（不进 APK，供 Unity / 人工检查）
│   └── card_source/         # 卡面底图（不进 APK）
├── scripts/main.gd      # 街区、真人、卡片、捏脸、10 部位、atlas 合成、UI
├── unity/               # Unity 6 / 团结引擎 2.0 + URP 正式工程
└── .github/workflows/build-apk.yml
```

## 验收口径

- 覆盖安装不提示签名冲突、不用卸载；进游戏自动竖屏
- **画面里是穿衣服的真人，不再是方块**；城市是写实街景与立面
- 底部点任意一张卡，衣服/配色/配件立刻换样，有 toast 和状态栏反馈
- 点人物卡连脸一起换、点服装卡脸不变
- 捏脸滑条拖动时脸真的变形，走动四肢摆动；10 部位按钮切无/轻/重有变化
- 中端安卓连玩 15 分钟 FPS ≥ 24、机身不烫到握不住

## 诚实的边界

1. **仍不是 I 社 / GTA 画质**：人体是 MakeHuman 参数化网格（13,380 顶点，比例正确但无扫描毛孔皱纹），衣服是贴图而非独立布料网格，没有布料物理。捏脸项 34 morph + 7 外观 vs I 社上百项，服装资产量差几个数量级。
2. **卡面与 3D 人还没一一对应**：人物卡的立绘与 atlas 的脸同源（同一张生成图裁的），但 3D 身形仍共用一套网格。
3. `unity/` 的 C# 未在 Unity 内编译验证；沙盒无 Unity，个别版本 API 名称差异按编译器提示微调。
4. **没在真机上跑过**：CI 证明引擎启动、跑帧、卡片数据读出重建、atlas 合成、签名可覆盖；帧率与温度请用中端机实测。CI 的 headless 无渲染器模式会刷 `ERROR: Parameter "m" is null` 这类引擎级噪声（前几版也有），不是脚本错误。
5. 本期不含无缝大世界流式加载、昼夜天气、NPC、联机、物理布料、内购、账号云存档、iOS 包。

## 路线图

| 阶段 | 内容 | 状态 |
|---|---|---|
| M1++++ | PNG 内嵌数据卡、读卡重建、17 组捏脸 + 7 外观项、10 部位换装 | ✅ |
| **M1+++++** | 删除方块装备；贴身写实 atlas；写实城市贴图 | ✅ |
| **M1++++++** | **接入 UMA/Frever/angelica/knead_proj/FaceDecal 内核：37 骨骼、46 捏脸、14 槽、5 妆容、体型驱动衣服、四档画质** | ✅ 本仓库 |
| M2 | 把 `AvatarPartSwap` 换成 UMA 3 `DynamicCharacterAvatar`（网格合并 / 贴图合批 / LOD / Addressables）；MetaHuman / CC5 高模按卡一一对应、布料物理、Megascans 扫描街区、ASTC | ⬜ |
| M3 | 软著 / APP 备案 / 隐私合规 / TapTap / Google Play API 36 + AAB | ⬜ |
| M4 | 版号与商业化 | ⬜ |

## 许可

工程代码 MIT，见 [LICENSE](LICENSE)。主角色 MakeHuman Community CC0 1.0；AI 生成素材仅作原型演示、不单独转售；其余来源见各目录 README。

### APK Manifest 实证（不是只看配置）

CI 用 `aapt dump xmltree` 直接读 APK 里的二进制 `AndroidManifest.xml`：

```
Manifest screenOrientation 行: ['A: android:screenOrientation(0x0101001e)=(type 0x10)0x1']
竖屏判定: OK
```

`0x1` 即 Android `ActivityInfo.SCREEN_ORIENTATION_PORTRAIT = 1`。这条断言已写进 CI 强校验，以后方向漂移会直接卡住构建。
