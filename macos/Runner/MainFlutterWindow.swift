import Cocoa
import FlutterMacOS
import WebKit

class MainFlutterWindow: NSWindow {
  private var loginChannel: FlutterMethodChannel?
  private var webLogin: DesktopWebLogin?
  private var playerWindowChannel: FlutterMethodChannel?
  private var playerWindowFrame: NSRect?
  private var playerWindowStyle: NSWindow.StyleMask?
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController.init()
    self.contentViewController = flutterViewController
    self.minSize = NSSize(width: 800, height: 600)
    self.setContentSize(NSSize(width: 1100, height: 760))
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)
    let windowChannel = FlutterMethodChannel(name: "pilipala/desktop_window",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    playerWindowChannel = windowChannel
    windowChannel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(FlutterError(code: "window_closed", message: "窗口已关闭", details: nil))
        return
      }
      switch call.method {
      case "enterPlayerFullscreen":
        // If macOS itself already owns fullscreen, leave that state untouched.
        if self.playerWindowFrame == nil && !self.styleMask.contains(.fullScreen) {
          guard let screen = self.screen else {
            result(FlutterError(code: "screen_unavailable", message: "无法获取当前显示器", details: nil))
            return
          }
          self.playerWindowFrame = self.frame
          self.playerWindowStyle = self.styleMask
          self.styleMask = [.borderless, .resizable]
          self.setFrame(screen.frame, display: true)
        }
        result(nil)
      case "exitPlayerFullscreen":
        if let frame = self.playerWindowFrame, let style = self.playerWindowStyle {
          self.styleMask = style
          self.setFrame(frame, display: true)
          self.playerWindowFrame = nil
          self.playerWindowStyle = nil
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    let channel = FlutterMethodChannel(
      name: "pilipala/desktop_login", binaryMessenger: flutterViewController.engine.binaryMessenger)
    loginChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      switch call.method {
      case "start":
        guard self.webLogin == nil else {
          result(FlutterError(code: "busy", message: "登录窗口已打开", details: nil))
          return
        }
        let arguments = call.arguments as? [String: Any]
        guard let userAgent = arguments?["userAgent"] as? String,
              !userAgent.isEmpty, userAgent.count < 1024 else {
          result(FlutterError(code: "arguments", message: "缺少登录浏览器配置", details: nil))
          return
        }
        let login = DesktopWebLogin(parent: self, userAgent: userAgent) { [weak self] value in
          self?.webLogin = nil
          result(value)
        }
        self.webLogin = login
        login.start()
      case "cancel":
        self.webLogin?.finish(nil)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    super.awakeFromNib()
  }
}

/// Owns one temporary authentication session; credentials never enter logs.
private final class DesktopWebLogin: NSObject, WKNavigationDelegate, WKUIDelegate, WKHTTPCookieStoreObserver, NSWindowDelegate {
  private weak var parent: NSWindow?
  private let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 800, height: 720),
                             styleMask: [.titled, .closable, .resizable, .miniaturizable],
                             backing: .buffered, defer: false)
  private let webView: WKWebView
  private let status = NSTextField(labelWithString: "请在网页登录，完成后将自动同步账号")
  private var completion: ((Any?) -> Void)?
  private var collectingCookies = false
  private var pendingCookieCheck = false

  init(parent: NSWindow, userAgent: String, completion: @escaping (Any?) -> Void) {
    self.parent = parent
    self.completion = completion
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    webView = WKWebView(frame: .zero, configuration: configuration)
    webView.customUserAgent = userAgent
    super.init()
  }

  func start() {
    panel.title = "登录哔哩哔哩"
    panel.delegate = self
    panel.isReleasedWhenClosed = false
    panel.minSize = NSSize(width: 560, height: 600)
    if let screen = parent?.screen ?? NSScreen.main {
      let available = screen.visibleFrame.size
      panel.setContentSize(NSSize(width: min(800, available.width - 60),
                                  height: min(720, available.height - 80)))
    }
    webView.navigationDelegate = self
    webView.uiDelegate = self
    webView.configuration.websiteDataStore.httpCookieStore.add(self)
    let cancel = NSButton(title: "取消", target: self, action: #selector(cancelLogin))
    let reload = NSButton(title: "重新加载", target: self, action: #selector(reloadPage))
    let done = NSButton(title: "完成登录", target: self, action: #selector(collectCookies))
    let buttons = NSStackView(views: [cancel, reload, done])
    buttons.spacing = 12
    let content = NSStackView(views: [status, webView, buttons])
    content.orientation = .vertical
    content.spacing = 12
    content.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
    content.translatesAutoresizingMaskIntoConstraints = false
    panel.contentView!.addSubview(content)
    NSLayoutConstraint.activate([
      content.leadingAnchor.constraint(equalTo: panel.contentView!.leadingAnchor),
      content.trailingAnchor.constraint(equalTo: panel.contentView!.trailingAnchor),
      content.topAnchor.constraint(equalTo: panel.contentView!.topAnchor),
      content.bottomAnchor.constraint(equalTo: panel.contentView!.bottomAnchor),
      webView.widthAnchor.constraint(equalTo: content.widthAnchor, constant: -24),
      webView.heightAnchor.constraint(greaterThanOrEqualToConstant: 480)
    ])
    panel.center()
    panel.makeKeyAndOrderFront(nil)
    reloadPage()
  }

  @objc private func reloadPage() {
    status.stringValue = "请在网页登录，完成后将自动同步账号"
    webView.load(URLRequest(url: URL(string: "https://passport.bilibili.com/h5-app/passport/login")!))
  }

  @objc private func cancelLogin() { finish(nil) }

  @objc private func collectCookies() {
    inspectCookies(manual: true)
  }

  // Cookie updates can precede URL changes, and no navigation is required
  // after an XHR login. Observe the store instead of guessing a success URL.
  func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
    inspectCookies(manual: false)
  }

  private func inspectCookies(manual: Bool) {
    guard completion != nil else { return }
    if collectingCookies {
      pendingCookieCheck = true
      return
    }
    pendingCookieCheck = false
    collectingCookies = true
    webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
      guard let self = self, self.completion != nil else { return }
      self.collectingCookies = false
      let trusted = cookies.filter {
        ($0.domain == ".bilibili.com" || $0.domain == "bilibili.com") && $0.path == "/"
          && ($0.expiresDate == nil || $0.expiresDate! > Date())
      }
      let names = Set(trusted.filter { !$0.value.isEmpty }.map { $0.name })
      guard names.contains("SESSDATA"), names.contains("bili_jct"), names.contains("DedeUserID") else {
        if manual {
          self.status.stringValue = names.contains("SESSDATA")
            ? "已取得部分凭据，正在等待账号同步，请稍后再检查"
            : "网页尚未给此 Mac 登录凭据；手机端确认不代表此窗口已登录"
        }
        if self.pendingCookieCheck { self.inspectCookies(manual: false) }
        return
      }
      self.finish(trusted.map { cookie -> [String: Any] in
        var data: [String: Any] = ["name": cookie.name, "value": cookie.value,
          "domain": cookie.domain, "path": cookie.path,
          "secure": cookie.isSecure, "httpOnly": cookie.isHTTPOnly]
        if let expires = cookie.expiresDate {
          data["expires"] = Int64(expires.timeIntervalSince1970 * 1000)
        }
        return data
      })
    }
  }

  func finish(_ value: Any?) {
    guard let callback = completion else { return }
    completion = nil
    webView.configuration.websiteDataStore.httpCookieStore.remove(self)
    webView.stopLoading()
    webView.navigationDelegate = nil
    webView.uiDelegate = nil
    panel.delegate = nil
    panel.orderOut(nil)
    callback(value)
  }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    finish(nil)
    return true
  }

  func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
               decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
    // Captcha frames may start as about:blank before receiving their content.
    if navigationAction.request.url?.absoluteString == "about:blank",
       navigationAction.targetFrame?.isMainFrame == false {
      decisionHandler(.allow)
      return
    }
    if navigationAction.request.url?.scheme == "bilibili" {
      inspectCookies(manual: false)
      decisionHandler(.cancel)
      return
    }
    guard let url = navigationAction.request.url, url.scheme == "https",
          let host = url.host?.lowercased(),
          host == "bilibili.com" || host.hasSuffix(".bilibili.com") ||
          host == "geetest.com" || host.hasSuffix(".geetest.com") else {
      status.stringValue = "已阻止外部跳转，请在此窗口完成登录"
      decisionHandler(.cancel)
      return
    }
    decisionHandler(.allow)
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    inspectCookies(manual: false)
  }

  func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
               for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
    if navigationAction.targetFrame == nil { webView.load(navigationAction.request) }
    return nil
  }

  func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
               withError error: Error) {
    if (error as NSError).code != NSURLErrorCancelled {
      status.stringValue = "登录网页加载失败，请检查网络后重新加载"
    }
  }

  func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
    self.webView(webView, didFailProvisionalNavigation: navigation, withError: error)
  }
}
