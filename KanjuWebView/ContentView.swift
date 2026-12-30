import SwiftUI
import WebKit

final class WebViewBridge {
    static let shared = WebViewBridge()
    weak var webView: WKWebView?

    func goBack() {
        webView?.goBack()
    }

    func goForward() {
        webView?.goForward()
    }

    func reload() {
        webView?.reload()
    }
}

struct WebView: UIViewRepresentable {
    let url: URL
    @Binding var canGoBack: Bool
    @Binding var canGoForward: Bool
    @Binding var isLoading: Bool
    @Binding var title: String
    @Binding var progress: Double

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []

        // Conservative third-party ad blocking. Keep video/player requests untouched.
        let adHosts = [
            "doubleclick.net",
            "googlesyndication.com",
            "googleadservices.com",
            "adnxs.com",
            "adsrvr.org",
            "taboola.com",
            "outbrain.com",
            "popads.net",
            "popcash.net",
            "propellerads.com",
            "adsterra.com",
            "exoclick.com",
            "trafficjunky.net",
            "juicyads.com",
            "revcontent.com",
            "mgid.com",
            "criteo.com",
            "openx.net",
            "rubiconproject.com",
            "pubmatic.com",
            "smartadserver.com",
            "adform.net"
        ]

        let rules: [[String: Any]] = adHosts.map { host in
            let escapedHost = NSRegularExpression.escapedPattern(for: host)
            return [
                "trigger": [
                    "url-filter": ".*://([^/]+\\.)?\\(escapedHost)/.*"
                ],
                "action": [
                    "type": "block"
                ]
            ]
        }

        let userContentController = WKUserContentController()
        let orientationScript = """
        (function() {
          if (window.__kanjuFullscreenPatchInstalled) return;
          window.__kanjuFullscreenPatchInstalled = true;

          function notifyOrientation(mode) {
            try {
              window.webkit.messageHandlers.videoOrientation.postMessage(mode);
            } catch (_) {}
          }

          var style = document.createElement('style');
          style.textContent = `
            .kanju-web-fullscreen {
              position: fixed !important;
              inset: 0 !important;
              width: 100vw !important;
              height: 100vh !important;
              height: 100dvh !important;
              max-width: none !important;
              max-height: none !important;
              margin: 0 !important;
              z-index: 2147483000 !important;
              background: #000 !important;
              overflow: hidden !important;
              transform: none !important;
            }
            .kanju-web-fullscreen video {
              width: 100% !important;
              height: 100% !important;
              max-width: 100% !important;
              max-height: 100% !important;
              object-fit: contain !important;
            }
            .kanju-web-fullscreen [class*="danmaku"],
            .kanju-web-fullscreen [id*="danmaku"],
            .kanju-web-fullscreen [class*="barrage"],
            .kanju-web-fullscreen [id*="barrage"],
            .kanju-web-fullscreen [class*="bullet"],
            .kanju-web-fullscreen canvas {
              z-index: 2147483001 !important;
              pointer-events: none;
            }
            .kanju-web-fullscreen .kanju-fullscreen-exit {
              position: absolute !important;
              top: max(12px, env(safe-area-inset-top)) !important;
              right: max(12px, env(safe-area-inset-right)) !important;
              z-index: 2147483002 !important;
              width: 42px !important;
              height: 42px !important;
              border: 0 !important;
              border-radius: 22px !important;
              color: white !important;
              background: rgba(0,0,0,.55) !important;
              font: 28px/42px sans-serif !important;
              text-align: center !important;
              pointer-events: auto !important;
            }`;
          (document.head || document.documentElement).appendChild(style);

          var activeRoot = null;
          var previousScroll = 0;

          function isDanmaku(node) {
            if (!node || !node.matches) return false;
            return node.matches(
              '[class*="danmaku"],[id*="danmaku"],[class*="barrage"],[id*="barrage"],[class*="bullet"]'
            );
          }

          function findPlayerRoot(video) {
            var node = video;
            var fallback = video.parentElement || video;
            for (var i = 0; node && i < 8; i++, node = node.parentElement) {
              if (!node || node === document.body || node === document.documentElement) break;
              var rect = node.getBoundingClientRect();
              if (rect.width >= video.clientWidth * 0.85 &&
                  rect.height >= video.clientHeight * 0.75) {
                fallback = node;
              }
              var cls = (node.className && String(node.className)) || '';
              if (/player|video|dplayer|artplayer|播放器/i.test(cls)) return node;
            }
            return fallback;
          }

          function enterWebFullscreen(video) {
            if (activeRoot) return;
            var root = findPlayerRoot(video);
            if (!root) return;
            activeRoot = root;
            previousScroll = window.scrollY || 0;
            root.classList.add('kanju-web-fullscreen');

            var exit = document.createElement('button');
            exit.className = 'kanju-fullscreen-exit';
            exit.type = 'button';
            exit.setAttribute('aria-label', '退出全屏');
            exit.textContent = '×';
            exit.addEventListener('click', exitWebFullscreen);
            root.appendChild(exit);

            notifyOrientation('landscape');
            try { window.dispatchEvent(new Event('resize')); } catch (_) {}
          }

          function exitWebFullscreen() {
            if (!activeRoot) return;
            var root = activeRoot;
            activeRoot = null;
            root.classList.remove('kanju-web-fullscreen');
            var exit = root.querySelector('.kanju-fullscreen-exit');
            if (exit) exit.remove();
            notifyOrientation('portrait');
            try { window.dispatchEvent(new Event('resize')); } catch (_) {}
            window.scrollTo(0, previousScroll);
          }

          document.addEventListener('keydown', function(event) {
            if (event.key === 'Escape' && activeRoot) {
              event.preventDefault();
              exitWebFullscreen();
            }
          }, true);

          // iOS native video fullscreen isolates the video layer and hides page overlays.
          // Replace that entry point with a fullscreen player container so danmaku remains visible.
          try {
            var originalEnter = HTMLVideoElement.prototype.webkitEnterFullscreen;
            if (typeof originalEnter === 'function') {
              HTMLVideoElement.prototype.webkitEnterFullscreen = function() {
                enterWebFullscreen(this);
              };
            }
          } catch (_) {}

          // Hide the site's own promotional recommendation panel (not just third-party ad hosts).
          function hideSitePromotions() {
            var markers = ['官方靠谱推荐', '广告推荐', '推广广告', '赞助推荐'];
            document.querySelectorAll('body *').forEach(function(node) {
              if (!node || node.children.length > 8) return;
              var ownText = (node.children.length === 0 ? node.textContent : '');
              if (!ownText) return;
              ownText = ownText.trim();
              if (!markers.some(function(marker) { return ownText.indexOf(marker) !== -1; })) return;

              var container = node;
              for (var i = 0; i < 7 && container.parentElement; i++) {
                var candidate = container.parentElement;
                var imageCount = candidate.querySelectorAll('img').length;
                var text = (candidate.innerText || '').trim();
                if (imageCount >= 4 && text.length < 1200) {
                  container = candidate;
                  break;
                }
                container = candidate;
              }
              container.style.setProperty('display', 'none', 'important');
              container.setAttribute('data-kanju-ad-hidden', '1');
            });

            // Hide common explicitly-labelled ad containers while leaving the video/player intact.
            document.querySelectorAll(
              'iframe[src*="doubleclick"],iframe[src*="ads"],[class*="advertisement"],[id*="advertisement"],[class*="ad-banner"],[id*="ad-banner"]'
            ).forEach(function(node) {
              if (node.closest('video') || node.querySelector('video')) return;
              node.style.setProperty('display', 'none', 'important');
            });
          }

          function attachVideoListeners() {
            document.querySelectorAll('video').forEach(function(video) {
              if (video.__kanjuOrientationListener) return;
              video.__kanjuOrientationListener = true;
              video.addEventListener('webkitbeginfullscreen', function() {
                notifyOrientation('landscape');
              });
              video.addEventListener('webkitendfullscreen', function() {
                notifyOrientation('portrait');
              });
              video.addEventListener('webkitpresentationmodechanged', function() {
                if (!activeRoot) {
                  notifyOrientation(
                    video.webkitPresentationMode === 'fullscreen' ? 'landscape' : 'portrait'
                  );
                }
              });
            });
          }

          document.addEventListener('fullscreenchange', function() {
            if (!activeRoot) {
              notifyOrientation(document.fullscreenElement ? 'landscape' : 'portrait');
            }
          });

          attachVideoListeners();
          hideSitePromotions();
          document.addEventListener('DOMContentLoaded', function() {
            attachVideoListeners();
            hideSitePromotions();
          });
          new MutationObserver(function() {
            attachVideoListeners();
            hideSitePromotions();
          }).observe(document.documentElement, {
            childList: true,
            subtree: true
          });
        })();
        """
        userContentController.add(context.coordinator, name: "videoOrientation")
        userContentController.addUserScript(
            WKUserScript(
                source: orientationScript,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: false
            )
        )
        configuration.userContentController = userContentController

        let webView = WKWebView(
            frame: .zero,
            configuration: configuration
        )
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true

        WebViewBridge.shared.webView = webView

        webView.addObserver(
            context.coordinator,
            forKeyPath: "canGoBack",
            options: .new,
            context: nil
        )
        webView.addObserver(
            context.coordinator,
            forKeyPath: "canGoForward",
            options: .new,
            context: nil
        )
        webView.addObserver(
            context.coordinator,
            forKeyPath: "estimatedProgress",
            options: .new,
            context: nil
        )
        webView.addObserver(
            context.coordinator,
            forKeyPath: "title",
            options: .new,
            context: nil
        )
        webView.addObserver(
            context.coordinator,
            forKeyPath: "isLoading",
            options: .new,
            context: nil
        )

        // Compile and attach the blocker before the first page request.
        if let data = try? JSONSerialization.data(withJSONObject: rules),
           let encodedRules = String(data: data, encoding: .utf8) {
            WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: "KanjuWebViewAdBlockRules",
                encodedContentRuleList: encodedRules
            ) { ruleList, _ in
                DispatchQueue.main.async {
                    if let ruleList {
                        userContentController.add(ruleList)
                    }
                    webView.load(URLRequest(url: url))
                }
            }
        } else {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.removeObserver(coordinator, forKeyPath: "canGoBack")
        uiView.removeObserver(coordinator, forKeyPath: "canGoForward")
        uiView.removeObserver(coordinator, forKeyPath: "estimatedProgress")
        uiView.removeObserver(coordinator, forKeyPath: "title")
        uiView.removeObserver(coordinator, forKeyPath: "isLoading")
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        var parent: WebView

        init(_ parent: WebView) {
            self.parent = parent
        }

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            guard message.name == "videoOrientation",
                  let orientation = message.body as? String else {
                return
            }
            DispatchQueue.main.async {
                let fullscreen = orientation == "landscape"
                VideoOrientationManager.setVideoFullscreen(fullscreen)
                NotificationCenter.default.post(
                    name: Notification.Name("KanjuVideoFullscreenChanged"),
                    object: fullscreen
                )
            }
        }

        override func observeValue(
            forKeyPath keyPath: String?,
            of object: Any?,
            change: [NSKeyValueChangeKey: Any]?,
            context: UnsafeMutableRawPointer?
        ) {
            guard let webView = object as? WKWebView else {
                return
            }

            DispatchQueue.main.async {
                switch keyPath {
                case "canGoBack":
                    self.parent.canGoBack = webView.canGoBack
                case "canGoForward":
                    self.parent.canGoForward = webView.canGoForward
                case "estimatedProgress":
                    self.parent.progress = webView.estimatedProgress
                case "title":
                    self.parent.title = webView.title ?? ""
                case "isLoading":
                    self.parent.isLoading = webView.isLoading
                default:
                    break
                }
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }

            if let host = url.host,
               host.hasSuffix("kanju90.com") {
                decisionHandler(.allow)
                return
            }

            if navigationAction.navigationType == .linkActivated {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }

        func webView(
            _ webView: WKWebView,
            didStartProvisionalNavigation navigation: WKNavigation!
        ) {
            DispatchQueue.main.async {
                self.parent.isLoading = true
            }
        }

        func webView(
            _ webView: WKWebView,
            didFinish navigation: WKNavigation!
        ) {
            DispatchQueue.main.async {
                self.parent.isLoading = false
                self.parent.progress = 1.0
            }
        }

        func webView(
            _ webView: WKWebView,
            didFail navigation: WKNavigation!,
            withError error: Error
        ) {
            DispatchQueue.main.async {
                self.parent.isLoading = false
            }
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            DispatchQueue.main.async {
                self.parent.isLoading = false
            }
        }
    }
}

struct ContentView: View {
    @State private var canGoBack = false
    @State private var canGoForward = false
    @State private var isLoading = false
    @State private var title = ""
    @State private var progress = 0.0
    @State private var isVideoFullscreen = false

    let url = URL(string: "https://kanju90.com")!

    var body: some View {
        VStack(spacing: 0) {
            if !isVideoFullscreen {
                HStack {
                    Text(title.isEmpty ? "Kanju" : title)
                        .font(.headline)
                        .lineLimit(1)
                    Spacer()
                    if isLoading {
                        ProgressView().scaleEffect(0.8)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
            }

            GeometryReader { _ in
                VStack(spacing: 0) {
                    if !isVideoFullscreen && progress < 1.0 {
                        ProgressView(value: progress)
                            .progressViewStyle(.linear)
                            .frame(height: 3)
                    }
                    WebView(
                        url: url,
                        canGoBack: $canGoBack,
                        canGoForward: $canGoForward,
                        isLoading: $isLoading,
                        title: $title,
                        progress: $progress
                    )
                }
            }

            if !isVideoFullscreen {
                HStack(spacing: 34) {
                    Button { WebViewBridge.shared.goBack() } label: {
                        Image(systemName: "chevron.left").font(.title2)
                    }
                    .disabled(!canGoBack)
                    Button { WebViewBridge.shared.reload() } label: {
                        Image(systemName: "arrow.clockwise").font(.title2)
                    }
                    Button { WebViewBridge.shared.goForward() } label: {
                        Image(systemName: "chevron.right").font(.title2)
                    }
                    .disabled(!canGoForward)
                    Button {
                        if let url = URL(string: "https://kanju90.com") {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Image(systemName: "safari").font(.title2)
                    }
                }
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
                .background(.ultraThinMaterial)
            }
        }
        .ignoresSafeArea(edges: isVideoFullscreen ? .all : .bottom)
        .animation(.easeInOut(duration: 0.2), value: isVideoFullscreen)
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("KanjuVideoFullscreenChanged"))) { notification in
            if let fullscreen = notification.object as? Bool {
                isVideoFullscreen = fullscreen
            }
        }
    }
}

#Preview {
    ContentView()
}
