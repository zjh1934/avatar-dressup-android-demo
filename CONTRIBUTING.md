# 贡献指南

这个仓库的定位是**可验收的最小原型**，一条硬规矩：

> 任何让原型变大的改动，先开 Issue 讨论，别直接塞进 PR。

## 三条不能动的红线

1. `export_presets.cfg` 里的 `package/unique_name` — 改了用户就得卸载重装。
2. `android/debug.keystore` — 换了签名同样要卸载。CI 会强校验。
3. `screen/orientation=0` 与 `project.godot` 的横屏设置 — 这一版就是横屏。

要改版本，只改 `package/version/name` 和 `RELEASE_NOTES.md`，**不要改 tag `v0.1.0` 和 APK 文件名**（直链要永久不变）。

## 能直接提的

- 骨骼动画切换、摇杆手感、装备穿模、横屏 UI 在某分辨率下错位
- 中端机掉帧 / 发热的具体机型与复现步骤
- CI 构建失败、Godot 版本兼容问题
- 文档错别字、直链失效、安装说明不清楚

## 请先讨论的

开放世界流式加载、NPC、联机、内购、账号体系、写实扫描角色接入、换引擎到 Unity/UE。这些属于 M2 及以后。

## 提交前自检

```bash
# Godot 4.3 打开项目，Run 一次，确认横屏、模型会动、摇杆能走
godot --headless --path . --editor --quit
godot --headless --path . --export-debug "Android" /tmp/test.apk
```

- 不要提交 `*.apk` / `*.aab` / `.godot/` / 任何私密发布密钥；`android/debug.keystore` 是**演示签名**，可以入库
- 新模型必须带骨骼动画，且写明来源与许可，放进 `assets/models/README.md`
- 改了 `scripts/main.gd` 的交互，请同步更新 README「这一版能玩到什么」与 RELEASE_NOTES

## 发版

push 到 `main` 只构建 + 上传 artifact 并校验包名/签名；刷新 Release 请在 Actions 手动 `Run workflow`，它会重建 `v0.1.0` 并覆盖 APK，直链不变。
