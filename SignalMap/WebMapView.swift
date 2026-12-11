import SwiftUI
import WebKit
import CoreLocation
import UIKit

/// 把 App 內附的 index.html（紅綠燈倒數地圖網頁）放進 WKWebView 顯示。
/// - 紀錄跟網頁版一樣存在 localStorage，只存在這支手機的 App 裡。
/// - 定位改用 iOS 原生 GPS（CoreLocation），避免網頁定位每次都要再問一次。
/// - 「下載備份」會跳出分享選單，可以存到「檔案」或傳給自己。
struct WebMapView: UIViewRepresentable {
    /// 固定的 https 網址當作網頁來源，讓 localStorage 每次開啟都是同一份，
    /// 也讓網頁被視為安全連線（定位、剪貼簿需要）。這個網址不會真的連線。
    static let baseURL = URL(string: "https://signal-map.local/")!

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()

        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "geo")
        controller.addUserScript(WKUserScript(source: Self.geolocationShim,
                                              injectionTime: .atDocumentStart,
                                              forMainFrameOnly: true))
        config.userContentController = controller

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = UIColor(red: 0xEC / 255.0, green: 0xEF / 255.0, blue: 0xF3 / 255.0, alpha: 1)
        webView.scrollView.bounces = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        context.coordinator.webView = webView

        if let url = Bundle.main.url(forResource: "index", withExtension: "html"),
           let html = try? String(contentsOf: url, encoding: .utf8) {
            webView.loadHTMLString(html, baseURL: Self.baseURL)
        } else {
            webView.loadHTMLString("<p style='font:20px sans-serif;padding:24px'>找不到地圖網頁檔案。</p>", baseURL: Self.baseURL)
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    // 用原生 GPS 取代網頁的 navigator.geolocation
    static let geolocationShim = """
    (function () {
      var watches = {}, nextId = 1, last = null;
      function post(m) { try { window.webkit.messageHandlers.geo.postMessage(m); } catch (e) {} }
      function toPos(p) {
        return { coords: { latitude: p.lat, longitude: p.lng, accuracy: p.acc, altitude: null,
                           altitudeAccuracy: null, heading: p.heading, speed: p.speed },
                 timestamp: p.t };
      }
      window.__signalMapFix = function (p) {
        last = p;
        var pos = toPos(p);
        Object.keys(watches).forEach(function (k) { try { watches[k].ok(pos); } catch (e) {} });
      };
      window.__signalMapError = function (code, msg) {
        var err = { code: code, message: msg, PERMISSION_DENIED: 1, POSITION_UNAVAILABLE: 2, TIMEOUT: 3 };
        Object.keys(watches).forEach(function (k) {
          var w = watches[k]; if (w && w.err) { try { w.err(err); } catch (e) {} }
        });
      };
      var geo = {
        watchPosition: function (ok, err) {
          var id = nextId++;
          watches[id] = { ok: ok, err: err };
          post({ cmd: "start" });
          if (last) setTimeout(function () { if (watches[id]) watches[id].ok(toPos(last)); }, 0);
          return id;
        },
        clearWatch: function (id) {
          delete watches[id];
          if (Object.keys(watches).length === 0) post({ cmd: "stop" });
        },
        getCurrentPosition: function (ok, err, opt) {
          var id = geo.watchPosition(function (p) { geo.clearWatch(id); ok(p); },
                                     function (e) { geo.clearWatch(id); if (err) err(e); }, opt);
        }
      };
      try { Object.defineProperty(navigator, "geolocation", { value: geo, configurable: true }); } catch (e) {}
    })();
    """

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate,
                             WKDownloadDelegate, CLLocationManagerDelegate {
        weak var webView: WKWebView?
        private let location = CLLocationManager()
        private var wantsLocation = false
        private var downloadFiles: [ObjectIdentifier: URL] = [:]

        override init() {
            super.init()
            location.delegate = self
            location.desiredAccuracy = kCLLocationAccuracyBestForNavigation
            location.activityType = .automotiveNavigation
            location.distanceFilter = kCLDistanceFilterNone
        }

        // MARK: 定位

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard message.name == "geo",
                  let body = message.body as? [String: Any],
                  let cmd = body["cmd"] as? String else { return }
            if cmd == "start" {
                wantsLocation = true
                switch location.authorizationStatus {
                case .notDetermined:
                    location.requestWhenInUseAuthorization()
                case .denied, .restricted:
                    sendError(code: 1, message: "沒有定位權限")
                default:
                    askForPreciseLocation()
                    location.startUpdatingLocation()
                }
            } else if cmd == "stop" {
                wantsLocation = false
                location.stopUpdatingLocation()
            }
        }

        func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
            guard wantsLocation else { return }
            switch manager.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways:
                askForPreciseLocation()
                manager.startUpdatingLocation()
            case .denied, .restricted:
                sendError(code: 1, message: "沒有定位權限")
            default:
                break
            }
        }

        /// 使用者關掉「精確位置」時，iOS 只給誤差好幾公里的概略位置。
        /// 這裡請 iOS 跳出「暫時允許精確位置」的詢問（說明文字在 Info.plist）。
        private func askForPreciseLocation() {
            if location.accuracyAuthorization == .reducedAccuracy {
                location.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "CountdownNearby")
            }
        }

        func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
            guard let loc = locations.last, let webView = webView else { return }
            let heading = loc.course >= 0 ? String(loc.course) : "null"
            let speed = loc.speed >= 0 ? String(loc.speed) : "null"
            let t = Int(loc.timestamp.timeIntervalSince1970 * 1000)
            let js = "window.__signalMapFix && window.__signalMapFix({lat:\(loc.coordinate.latitude),lng:\(loc.coordinate.longitude),acc:\(max(0, loc.horizontalAccuracy)),heading:\(heading),speed:\(speed),t:\(t)});"
            webView.evaluateJavaScript(js, completionHandler: nil)
        }

        func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
            if let e = error as? CLError, e.code == .denied {
                sendError(code: 1, message: "沒有定位權限")
            } else {
                sendError(code: 2, message: "暫時收不到 GPS 訊號")
            }
        }

        private func sendError(code: Int, message: String) {
            webView?.evaluateJavaScript("window.__signalMapError && window.__signalMapError(\(code), \"\(message)\");",
                                        completionHandler: nil)
        }

        // MARK: 連結與下載

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     preferences: WKWebpagePreferences,
                     decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
            if navigationAction.shouldPerformDownload || navigationAction.request.url?.scheme == "blob" {
                decisionHandler(.download, preferences)
                return
            }
            // 地圖上的外部連結（例如 OpenStreetMap 版權說明、Google 地圖）用 Safari 或對應 App 開
            if navigationAction.navigationType == .linkActivated,
               let url = navigationAction.request.url,
               url.host != WebMapView.baseURL.host {
                UIApplication.shared.open(url)
                decisionHandler(.cancel, preferences)
                return
            }
            decisionHandler(.allow, preferences)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            decisionHandler(navigationResponse.canShowMIMEType ? .allow : .download)
        }

        func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
            download.delegate = self
        }

        func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
            download.delegate = self
        }

        func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                      suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
            let name = suggestedFilename.isEmpty ? "路口倒數備份.json" : suggestedFilename
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent(name)
            downloadFiles[ObjectIdentifier(download)] = url
            completionHandler(url)
        }

        func downloadDidFinish(_ download: WKDownload) {
            guard let url = downloadFiles.removeValue(forKey: ObjectIdentifier(download)) else { return }
            DispatchQueue.main.async { self.share(url) }
        }

        func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
            downloadFiles.removeValue(forKey: ObjectIdentifier(download))
        }

        private func share(_ url: URL) {
            guard let top = Self.topViewController() else { return }
            let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            sheet.popoverPresentationController?.sourceView = top.view
            top.present(sheet, animated: true)
        }

        // MARK: 網頁的 alert / confirm

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            guard let top = Self.topViewController() else { completionHandler(); return }
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "好", style: .default) { _ in completionHandler() })
            top.present(alert, animated: true)
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            guard let top = Self.topViewController() else { completionHandler(false); return }
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
            alert.addAction(UIAlertAction(title: "確定", style: .default) { _ in completionHandler(true) })
            top.present(alert, animated: true)
        }

        private static func topViewController() -> UIViewController? {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            let window = scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
            var top = window?.rootViewController
            while let presented = top?.presentedViewController { top = presented }
            return top
        }
    }
}
