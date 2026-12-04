# 贡献指南

欢迎提 Issue / PR。这个仓库的定位是**可验收的最小原型**，所以有一条硬规矩：

> 任何让原型变大的改动，先开 Issue 讨论，别直接塞进 PR。

## 能直接提的

- 捏脸滑条映射不合理、换装穿模、摇杆手感、触控冲突
- 中端机掉帧 / 发热的具体机型与复现步骤
- CI 构建失败、Gradle / AGP 版本兼容问题
- 文档错别字、直链失效、安装说明不清楚

## 请先讨论的

开放世界流式加载、NPC、联机、内购、账号体系、写实扫描资产接入、换引擎。这些属于 M2 及以后，会改变验收口径。

## 提交前自检

```bash
node --check app/src/main/assets/www/app.js
python3 -m http.server 8080 --directory app/src/main/assets/www
# 浏览器打开 http://localhost:8080 点一遍
```

- 不要提交 `*.apk` / `*.aab` / `local.properties` / 任何密钥与凭据文件
- 不要往 `assets/www` 里引远程 CDN：原型必须离线可运行，新依赖请 vendor 进仓库并补许可说明
- 改了 `app.js` 的交互，请同步更新 README 的「这一版能玩到什么」与 RELEASE_NOTES

## 发版

push 到 `main` 只构建并上传 artifact；刷新 Release 请在 Actions 手动 `Run workflow`，它会重建 `v0.1.0` 并覆盖 APK，直链不变。
