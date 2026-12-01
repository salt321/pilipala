import Cocoa
import FlutterMacOS
import WebKit

class MainFlutterWindow: NSWindow {
  private var loginChannel: FlutterMethodChannel?
  private var webLogin: DesktopWebLogin?
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController.init()
    self.contentViewController = flutterViewController
    self.minSize = NSSize(width: 800, height: 600)
    self.setContentSize(NSSize(width: 1100, height: 760))
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)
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
        let login = DesktopWebLogin(parent: self) { [weak self] value in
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
private final class DesktopWebLogin: NSObject, WKNavigationDelegate, WKUIDelegate {
  private weak var parent: NSWindow?
  private let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 520, height: 620),
                             styleMask: [.titled], backing: .buffered, defer: false)
  private let webView: WKWebView
  private let status = NSTextField(labelWithString: "请在网页登录，然后点击“完成登录”")
  private var completion: ((Any?) -> Void)?

  init(parent: NSWindow, completion: @escaping (Any?) -> Void) {
    self.parent = parent
    self.completion = completion
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    webView = WKWebView(frame: .zero, configuration: configuration)
    super.init()
  }

  func start() {
    panel.title = "登录哔哩哔哩"
    webView.navigationDelegate = self
    webView.uiDelegate = self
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
    parent?.beginSheet(panel)
    reloadPage()
  }

  @objc private func reloadPage() {
    status.stringValue = "请在网页登录，然后点击“完成登录”"
    webView.load(URLRequest(url: URL(string: "https://passport.bilibili.com/h5-app/passport/login")!))
  }

  @objc private func cancelLogin() { finish(nil) }

  @objc private func collectCookies() {
    webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
      guard let self = self, self.completion != nil else { return }
      let trusted = cookies.filter {
        ($0.domain == ".bilibili.com" || $0.domain == "bilibili.com") && $0.path == "/"
          && ($0.expiresDate == nil || $0.expiresDate! > Date())
      }
      guard trusted.contains(where: { $0.name == "SESSDATA" && !$0.value.isEmpty }) else {
        self.status.stringValue = "尚未取得登录凭据，请先完成网页中的登录"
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
    webView.stopLoading()
    webView.navigationDelegate = nil
    webView.uiDelegate = nil
    parent?.endSheet(panel)
    panel.orderOut(nil)
    callback(value)
  }

  func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
               decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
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
