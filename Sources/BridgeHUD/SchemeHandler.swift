import Foundation
import WebKit
import HUDCore

/// Serves the web folder to the HUD page through `hud://app/...`.
final class SchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "hud"
    private let root: URL

    init(root: URL) {
        self.root = root
    }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else {
            task.didFailWithError(URLError(.badURL))
            return
        }
        guard let file = WebAssets.resolve(urlPath: url.path, root: root),
              let data = try? Data(contentsOf: file) else {
            Log.write("web 404 \(url.path)")
            let response = HTTPURLResponse(url: url, statusCode: 404, httpVersion: "HTTP/1.1",
                                           headerFields: ["Content-Type": "text/plain", "Cache-Control": "no-store"])!
            task.didReceive(response)
            task.didReceive(Data("not found".utf8))
            task.didFinish()
            return
        }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
            "Content-Type": WebAssets.mimeType(forExtension: file.pathExtension),
            "Content-Length": String(data.count),
            "Cache-Control": "no-store",
        ])!
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}
