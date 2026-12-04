# 3D 模型来源与许可

本项目里的「人」是**真实 3D 模型文件**（glTF 2.0 / GLB，带骨骼与动画），不是用代码拼出来的几何体。

| 文件 | 内容 | 骨骼 / 动画 | 来源 | 许可 |
|---|---|---|---|---|
| `Soldier.glb` | 写实军装人形（默认角色） | 49 骨骼；`Idle` / `Walk` / `Run` / `TPose` 四段动画 | three.js examples（原 Mixamo「Vanguard」） | **原型演示用**；正式商用发行前请替换为自有或已授权资产，勿单独转售模型文件 |
| `CesiumMan.glb` | 西装人形（可切换角色） | 19 骨骼；1 段走路动画 | Khronos glTF-Sample-Models | CC BY 4.0，需署名 Khronos Group / Cesium |
| `Fox.glb` | 场景里循环跑动的狐狸 | 24 骨骼；`Survey` / `Walk` / `Run` | Khronos glTF-Sample-Models | CC BY 4.0，需署名 Khronos Group |

## 为什么用示例模型

这一版要验证的是「引擎里能不能正确导入带骨骼动画的 3D 人、能不能横屏跑、能不能固定签名覆盖安装」，所以用许可清晰、体积小的示例资产先把管线打通。

## 换成写实扫描级角色

正式项目应换成 Character Creator 5 或 MetaHuman 导出的角色（UE 5.6 起 MetaHuman 允许用于任意引擎、可商用），或 Fab 上的写实角色包，并满足：

- **带 BlendShape / morph target**：才能做真正的五官级捏脸。上面三个示例模型都没有 morph targets，所以当前捏脸是「骨骼缩放 + 材质 + 外挂装备」级别，精度有限，README 里已写明。
- **移动端减面**：角色控制在 4–6 万面、单套服装 3–8 千面，做 3 档 LOD。
- **贴图降级**：全量 ASTC，皮肤 6×6、场景 8×8，关掉 Read/Write。
- **共享骨架**：所有服装部件绑到同一套骨骼，运行时只换 Mesh，不换 Skeleton。

`Soldier.glb` 根节点自带 `scale = 0.01`，导入后角色高约 1.83 个单位（米），无需额外缩放。`Fox.glb` 原始单位为厘米，代码里按 0.01 缩放。
