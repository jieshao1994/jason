# Kanju WebView

一个使用 SwiftUI 与 WKWebView 编写的 iOS 网页容器。

## 功能

- 加载 `https://kanju90.com`
- 前进、后退、刷新
- 顶部加载进度条
- 显示网页标题
- 支持手势返回
- 视频内联播放
- 非目标域名链接使用 Safari 打开

## 使用方法

1. 使用 Xcode 打开 `KanjuWebView.xcodeproj`。
2. 在 `Signing & Capabilities` 中选择自己的 Apple ID 开发团队。
3. 连接 iPhone，选择设备并运行。
4. 首次安装后，在 iPhone 的“设置 → 通用 → VPN 与设备管理”中信任开发者证书。

## 修改网址

打开 `KanjuWebView/ContentView.swift`，搜索：

```swift
let url = URL(string: "https://kanju90.com")!
```

替换为目标网址。

如果需要限制只在 App 内打开某个域名，修改：

```swift
host.hasSuffix("kanju90.com")
```

## 说明

- 免费 Apple ID 可以进行真机调试，但签名通常会在 7 天后过期。
- 若网站通过 CloudFront 限制地区访问，WebView 同样会收到 403。
- 本项目仅作为网页容器示例，不包含任何网站内容、视频资源或绕过访问限制的功能。

## 云端编译

仓库已配置 GitHub Actions：提交源码变更后会自动尝试构建未签名 IPA，也可在仓库的 Actions 页面手动运行 “Build KanjuWebView IPA”。

CI build command now explicitly selects the KanjuWebView scheme.


Ad filtering: the iOS WKWebView build includes conservative third-party ad-domain blocking while preserving the site's main video and playback requests.
