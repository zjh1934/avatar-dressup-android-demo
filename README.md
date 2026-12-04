# 写实捏人换装原型（Android · M1 可玩壳）

[![构建 APK 并发布 Release](https://github.com/zjh1934/avatar-dressup-android-demo/actions/workflows/build-apk.yml/badge.svg)](https://github.com/zjh1934/avatar-dressup-android-demo/actions/workflows/build-apk.yml)
![平台](https://img.shields.io/badge/Android-7.0%2B%20(API%2024)-3DDC84)
![许可](https://img.shields.io/badge/license-MIT-blue)

一句话：**装到安卓手机上就能跑**的捏脸 + 换装 + 庭院漫游原型。左摇杆走动、右侧拖动转视角、底部面板捏脸换装、右上角拍照，左上角常驻 FPS。

> 这是给「零代码发起人 + 外包团队」用的**可验收原型壳**，不是写实资产成品。角色与场景由程序化几何生成，用来先锁死「观感、交互、中端机帧率」三件事；写实扫描资产按 M1 采购后再替换。详见文末「诚实的边界」。

## 直接下载安装

**APK 直链（Release 资产）**：

`https://github.com/zjh1934/avatar-dressup-android-demo/releases/download/v0.1.0/avatar-dressup-demo.apk`

[打开 Release 页面](https://github.com/zjh1934/avatar-dressup-android-demo/releases/tag/v0.1.0) · [查看全部 Release](https://github.com/zjh1934/avatar-dressup-android-demo/releases)

安装方式：手机浏览器打开直链 → 下载 APK → 允许「安装未知来源应用」→ 安装。包体很小，debug 签名可直接安装，无需 Google Play，无需登录，无需联网。

## 这一版能玩到什么

| 模块 | 内容 |
|---|---|
| 角色 | 1 个可控角色，头部/躯干/四肢/鞋/发型分部件 |
| 捏脸 | 15 个滑条：脸宽、脸长、下颌、颧骨、眼距、眼高、眼大小、鼻高、鼻宽、嘴宽、身高、胖瘦、腿长、肩宽、肤色 |
| 换装 | 8 套一键套装 + 上衣/下装/鞋履/发型 4 个独立槽位，可任意混搭 |
| 世界 | 约 60m × 60m 庭院：地面、小路、20 棵树、三面围墙、雾与天空 |
| 操作 | 左手虚拟摇杆走动、右侧拖动转视角、拍照（长按图片保存） |
| 性能 | 左上角常驻 FPS，无实时阴影 / 无后处理，按中端机预算制作 |

**本期明确不做**（写进外包合同「本期不含」）：无缝大世界与流式加载、昼夜天气、NPC 与任务、多人联机、物理布料、内购商城、账号与云存档、捏脸数据上传、自拍捏脸、任何联网 SDK、iOS 包。

## 技术栈

- **容器**：Android 原生 `WebView`（Java，零第三方依赖，minSdk 24 / targetSdk 35）
- **3D**：three.js r128，已 vendor 进 `app/src/main/assets/www/three.min.js`，**离线可运行**
- **构建**：Android Gradle Plugin 8.6.1 + Gradle 8.9 + JDK 17
- **CI/CD**：GitHub Actions `ubuntu-latest` → `assembleDebug` → 上传 artifact → `workflow_dispatch` 时自动发布带 APK 的 Release

不用 Unity，不用任何商业插件，不需要本地装 Android Studio 就能出包——这正是这个仓库存在的意义：**把「能不能跑起来」从口头承诺变成一条可点的直链**。

## 目录结构

```
.
├── app/
│   ├── build.gradle
│   └── src/main/
│       ├── AndroidManifest.xml
│       ├── java/com/yuanbao/avatardressup/MainActivity.java
│       ├── res/values/{strings,styles}.xml
│       └── assets/www/
│           ├── index.html        # 竖屏 UI 骨架
│           ├── style.css         # 移动端触控样式
│           ├── app.js            # 3D 场景、捏脸映射、换装、摇杆、FPS
│           └── three.min.js      # 离线 three.js r128
├── .github/workflows/build-apk.yml
├── .github/ISSUE_TEMPLATE/bug_report.md
├── settings.gradle / build.gradle / gradle.properties
├── RELEASE_NOTES.md / CHANGELOG.md / CONTRIBUTING.md / LICENSE
└── README.md
```

## 本地预览（不开 Android Studio）

`assets/www` 是标准静态站点，直接起个服务器就能在电脑浏览器里点：

```bash
cd app/src/main/assets/www
python3 -m http.server 8080
# 打开 http://localhost:8080
```

电脑浏览器用鼠标也能拖动右侧转视角；摇杆需要触摸，可用浏览器设备模拟模式。

## 重新出包 / 发 Release

1. 改完代码 push 到 `main`：会自动跑一次构建并上传 `app-debug-apk` artifact。
2. 要刷新 Release：在 Actions 页对 **构建 APK 并发布 Release** 点 `Run workflow`（`workflow_dispatch`）。工作流会重建同名 `v0.1.0` Release 并覆盖 APK，**直链保持不变**。
3. 也可以自己本地构建：`gradle assembleDebug`，产物在 `app/build/outputs/apk/debug/app-debug.apk`。

## 验收口径（给外包 / 给你自己）

按 M1 原型标准，在中端安卓机（骁龙 7 系 / 天玑 8 系档）上：

- 连续走动 15 分钟，FPS ≥ 24，机身不烫到握不住
- 捏脸滑条拖到两端不裂模、不穿帮
- 任意混搭 10 次换装无明显穿模，1 秒内完成
- 退出重进不闪退，首屏无黑屏、无需联网
- 交付物必须含**完整工程源码 + 所有素材订单凭证**，不接受「只有 APK」

## 路线图

| 阶段 | 内容 | 状态 |
|---|---|---|
| M1 | 本仓库：1 角色 + 捏脸 + 换装 + 60m 庭院 + 真机 APK | ✅ 已完成 |
| M2 | 300m 连续可逛区域、20 套服装、Addressables 分包、ASTC、三档画质、Adaptive Performance | ⬜ 待启动 |
| M3 | 软著 / APP 备案 / 隐私合规 / 防沉迷 / TapTap 开放试玩 / Google Play API 36 + AAB | ⬜ 待启动 |
| M4 | 版号与商业化（国内内购需版号，周期以月计） | ⬜ 待启动 |

## 诚实的边界

1. **美术是占位**：现在的「写实」是几何 + PBR 材质的观感示意，不是 MetaHuman / Quixel 扫描级资产。真实写实管线需采购 Character Creator 5 或 MetaHuman（UE 5.6 起允许用于任意引擎、可商用）+ Fab 上的 Quixel Megascans（FBX/glTF、引擎无关），再做减面重拓扑、LOD、ASTC 降级——这一步必须买美术和 TA 的工时。
2. **引擎是壳**：这个仓库用 WebView 是为了让「零代码、无本地 Android SDK」也能立刻拿到一个能装的包。正式项目建议团结引擎 2.0（大陆可用，Unity 6 已在中国大陆/港澳下架）+ URP，本原型的交互规格可直接作为验收清单复用。
3. **没在真机上跑过**：CI 只能证明 Android 工具链编译通过、页面资源齐全、JS 语法正确。真机帧率与温度请用上面的验收口径实测。
4. **合规**：本仓库不含任何内购、账号、联网 SDK、人脸上传；捏脸数据只留在本机内存。国内上架涉及版号、软著、APP 备案、实名防沉迷，与代码无关但要提前办。

## 许可

MIT，见 [LICENSE](LICENSE)。three.js r128 为 MIT，随包分发保留其许可声明。
