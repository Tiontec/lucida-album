<img src="artwork/LucidaAlbum.png" width="116" alt="澄影相册">

# 澄影相册 · Lucida Album

澄影相机的独立相册，沿用 iOS 与 Android 两端原有的液态玻璃导航、图库、精选集、搜索、调色盘和本地编辑工具。

[正式版本与下载](https://github.com/Tiontec/lucida-album/releases/latest) · [双端构建](https://github.com/Tiontec/lucida-album/actions/workflows/build.yml)

- [iOS 工程](ios) 基于澄影相机 [6.9.0](https://github.com/Tiontec/lucida-camera-iOS/tree/v6.9.0)，支持 iOS 15 及以上。
- [Android 工程](android) 基于澄影相机 [4.1.5](https://github.com/Tiontec/lucida-android-phone/tree/v4.1.5)，支持 Android 7.0 及以上。

两个应用使用独立标识，可与澄影相机共存。系统图库由用户授权访问。删除系统图库中的原件也会影响其他相册应用。相机沙盒里的私有原片、方案和本地记录无法自动共享。

图标取材于澄影第二期宣传片里的树影公路，采用钴蓝、暖白相纸和橙色句点。[查看图标原图](artwork/LucidaAlbum.png)

## 构建

- iOS 使用带 Metal 工具链的 Xcode 26 和 XcodeGen 2.49.1。在 ios 目录运行 `sh Tests/run.sh` 和 `xcodegen generate`。打开 LucidaAlbum.xcodeproj，选择开发团队后在 iPhone 安装。发布的 IPA 未签名。
- Android 使用 JDK 21、Android SDK 36、NDK 28.2.13676358、CMake 3.22.1。在 android 目录运行 `./gradlew :app:assembleDistribution :app:testDebugUnitTest`。正式发行只使用独立相册的发布证书。
- 两端下载均在 Releases 的 Assets 中。带平台名的 ZIP 是单独工程，名称以 LucidaAlbum-v 开头的源码 ZIP 包含双端工程、图标和完整工作流。

## 发行流程

1. 同步修改 ios/project.yml 与 android/app/build.gradle.kts 的版本和构建号，更新 CHANGES.md。运行 `python3 tools/versions.py` 检查一致性。
2. 推送 main。等待两端构建和测试通过后，从对应签名草稿下载 candidate.apk，在经过复核的同一提交上，使用配置好 Android Build Tools 36 与 GitHub CLI 的签名机执行 `python3 tools/sign_local.py 构建编号 candidate.apk release-signature.json`。签名机私钥与口令需独立备份，严禁加入仓库。
3. 从此次 main 提交创建 publish/ 开头的分支，仅提交并推送对应构建的 release-signature.json。该文件只包含公开签名块和校验信息，不包含私钥。禁止合并回主分支。工作流会核验构建、证书、包名和版本，在草稿中核对所有资产后正式发布并标记 Latest。
4. 如需自动签名，先保护 main 和 android-release 环境，限制部署分支并配置 LUCIDA_STORE_B64、LUCIDA_STORE_PASS、LUCIDA_KEY_ALIAS、LUCIDA_KEY_PASS 四项环境密钥，再从受保护的 main 手动运行发布工作流。未配置时使用离线签名。

仅当 iOS 目录、图标、工作流全局配置以及 Xcode 构建与测试步骤完全相同时，推送构建可复用 main 历史中已实际编译且整轮成功的 IPA。工作流会重新检查应用标识、版本、资源和权限并记录原始运行编号。手动运行双端构建可强制全量重编。
