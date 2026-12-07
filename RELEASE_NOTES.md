## v0.1.0 · 人体基座升级版 APK

**直接下载（直链永久不变）**：[avatar-dressup-demo.apk](https://github.com/zjh1934/avatar-dressup-android-demo/releases/download/v0.1.0/avatar-dressup-demo.apk)

装过上一版直接覆盖，不用卸。

### 先回答：「我那个医学解剖仓库里的人体模型能不能拿来用？」

我把 `zjh1934/AnatomyForge`（层见）整个拉下来、模型逐个拆开看了。**两套人体都不能直接拿来当这个游戏的主角，但其中一套的骨架标准把这件事救活了。**

| 来源 | 判定 | 实情 |
|---|---|---|
| `body-0..14.bin`（BodyParts3D 4.0 解剖分片） | ❌ 不能用 | 2,234 个独立器官网格、56.8 MB、0 骨骼 0 蒙皮 0 UV、CC BY 4.0 署名义**是「点肝脏看说明」的静态图谱，不是角色** |
| `human-base.glb`（Mesh2Motion 人体） | ⚠️ 借骨架，不借网格 | 7,399 顶点低模 mannequin、**66 骨骼 UE4 Mannequin 命名、CC0**，但 **0 动画 / 0 morph**、色板贴图不是写实皮肤 |
| 由它牵出的 Mesh2Motion / KinemIQ 动作库 | ✅ 这才是钥匙 | 250+ 个 **CC0** 人形动作，66 骨骼、命名与 `human-base.glb` 逐个一致：walk / run / jump 三段 / dance 五段 / backflip … |

完整评估、逐字段证据、许可对照、三条升级路线见 [docs/人体模型评估与方案.md](docs/人体模型评估与方案.md)（也在交付附件里）。

### 当前项目真正的病根

`[SMOKE] ... anims=0` —— GLB 里**一段动画都没有**。之前所谓「会动」只是 `_drive_rig()` 里一段 `sin()` 摆两条腿两条手臂，只有站着微晃 / 走 / 跑三态，**跳不了、跳不了舞**。

但底子不该推倒：13,380 顶点写实网格、34 个 morph（脸型+体型）、14 根脸部骨骼、37 骨骼蒙皮、圆柱 UV、8 套贴身 atlas、8 张数据卡，全都调通了。

### 这轮落地了什么（versionName 1.0.0）

**① 人真的能动了**
`tools/build_human_anims.py` 往 `HumanRealistic.glb` 追加 **8 段骨骼动画、349 帧**：
`Idle / Walk / Run / Sprint / Jump / Dance_Simple / Dance_BodyRoll / Dance_Charleston`。
真人从正弦摆动切到 **AnimationPlayer 播放**（除 Jump 外线性循环）；新增「动作」面板可手动点 8 个动作，摇杆走 / 动作键跑的自动切换保留。

**② 衣服贴身 / 脸能捏 / 肤色肤质能变**
- 蒙皮 + 圆柱 UV atlas + 14 槽叠色原样保留，动画只驱动骨骼，衣服随蒙皮一起变形
- 34 morph + 14 脸骨原样保留；**动画通道只写 23 根身体骨骼，脸骨完全不参与**，捏脸与动画互不干扰
- `tools/build_skin_variants.py` 预渲染 1024×1512 图层图集：**6 档肤色**（瓷白→深黑）+ **3 档皮肤纹理**（毛孔 / 雀斑 / 细纹）。运行时 `get_rect + blend_rect`，零逐像素循环；「妆容」面板新增切换钮

**③ 留了接真 CC0 动作的接口**
`tools/rig_map.json`：AnatomyForge / Mesh2Motion 的 66 骨骼 ↔ 当前 37 骨骼完整映射表，含四元数重定向公式（`q_delta = inverse(q_rest_src) * q_anim_src`）与 pelvis 位移缩放规则。将来接 250 个真动捕 clip 只需一个 retarget 脚本。

**④ 自动验证，不靠嘴说**
- `tools/verify_rig.py`：做**正运动学 FK**，逐帧把骨骼旋转累乘回全局坐标，断言 Jump 头起伏 > Idle+0.05、舞蹈手部变化 > Idle+0.05、Run 重心起伏 > Idle；输出 8×4 火柴人关键帧自查图
- CI 强制断言 GLB 里 8 段动画 / 37 骨骼 / 34 morph，运行时 `[ANIM] clips=8` 与 `[SKIN] layers ok`，APK 内 `skin_layers.bin`

### 为什么不直接搬 Mesh2Motion 的 CC0 动作

三个硬约束：那些 GLB 用 `EXT_meshopt_compression` 且**只嵌压缩流、不带 fallback 字节**；源是 T-pose 1.83 m、rest 节点带非零旋转，我们是手臂下垂 1.75 m、rest 单位四元数，硬套四元数会把人拧歪；`pelvis.translation` 是含 `z=0.9167` 基准的绝对值。所以这轮按自己的 rest pose 程序化生成，零依赖、零许可风险、每帧可自查。

### 自查图

- `tools/art_v2/动作关键帧自查.png`：8 段 × 4 关键帧等轴测火柴人，走跑的交叉步、Jump 腾空举臂、三段舞蹈姿态都看得见
- `tools/art_v2/皮肤档位预览.png`：6 档肤色 + 3 档肤质
- `docs/人体模型评估与方案.md`：完整评估与后续路线

### 诚实的边界

1. 仍是 **13,380 顶点参数化网格 + 贴图级写实**，不是扫描级高模；写实高模、布料物理、真动捕手势要靠路线 B（66 骨骼重绑）/ C（UMA、Frever 等 Unity 生态）。
2. 8 段动画是**程序化曲线**（正弦相位 + 抛物线 + 躯干波浪），姿态合理但达不到动捕的真人权重转移细腻度。
3. 肤色是图层叠色 + 细节贴图，不是次表面散射皮肤 shader，强光下偏平。
4. `unity/` 的 C# / shader 未在 Unity 内编译；直链仍是 Godot 验证壳；真机帧率与发热仍请实测。

包名 `com.yuanbao.avatardressup`、签名、横屏不变。
