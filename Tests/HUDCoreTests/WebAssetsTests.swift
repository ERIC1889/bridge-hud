import Testing
import Foundation
@testable import HUDCore

@Suite struct WebAssetsTests {
    let root = URL(fileURLWithPath: "/Users/x/hudweb")
    @Test func resolvesInsideRoot() {
        #expect(WebAssets.resolve(urlPath: "/", root: root)?.path == "/Users/x/hudweb/index.html")
        #expect(WebAssets.resolve(urlPath: "/js/main.js", root: root)?.path == "/Users/x/hudweb/js/main.js")
    }
    @Test func refusesPathsOutsideRoot() {
        #expect(WebAssets.resolve(urlPath: "/../secret.txt", root: root) == nil)
        #expect(WebAssets.resolve(urlPath: "/js/%2e%2e/%2e%2e/secret.txt", root: root) == nil)
    }
    @Test func mimeTypes() {
        #expect(WebAssets.mimeType(forExtension: "js") == "text/javascript")
        #expect(WebAssets.mimeType(forExtension: "html") == "text/html")
        #expect(WebAssets.mimeType(forExtension: "css") == "text/css")
        #expect(WebAssets.mimeType(forExtension: "svg") == "image/svg+xml")
        #expect(WebAssets.mimeType(forExtension: "bin") == "application/octet-stream")
    }
}
