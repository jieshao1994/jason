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
          function notifyOrientation(mode) {
            try {
              window.webkit.messageHandlers.videoOrientation.postMessage(mode);
            } catch (_) {}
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
                notifyOrientation(
                  video.webkitPresentationMode === 'fullscreen' ? 'landscape' : 'portrait'
                );
              });
            });
          }

          document.addEventListener('fullscreenchange', function() {
            notifyOrientation(document.fullscreenElement ? 'landscape' : 'portrait');
          });

          attachVideoListeners();
          document.addEventListener('DOMContentLoaded', attachVideoListeners);
          new MutationObserver(attachVideoListeners).observe(document.documentElement, {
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
                VideoOrientationManager.setVideoFullscreen(orientation == "landscape")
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

    let url = URL(string: "https://kanju90.com")!

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title.isEmpty ? "Kanju" : title)
                    .font(.headline)
                    .lineLimit(1)

                Spacer()

                if isLoading {
                    ProgressView()
                        .scaleEffect(0.8)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial)

            GeometryReader { _ in
                VStack(spacing: 0) {
                    if progress < 1.0 {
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

            HStack(spacing: 34) {
                Button {
                    WebViewBridge.shared.goBack()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.title2)
                }
                .disabled(!canGoBack)

                Button {
                    WebViewBridge.shared.reload()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.title2)
                }

                Button {
                    WebViewBridge.shared.goForward()
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.title2)
                }
                .disabled(!canGoForward)

                Button {
                    if let url = URL(string: "https://kanju90.com") {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Image(systemName: "safari")
                        .font(.title2)
                }
            }
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .background(.ultraThinMaterial)
        }
        .ignoresSafeArea(edges: .bottom)
    }
}

#Preview {
    ContentView()
}
