import Cocoa
import WebKit

final class RuffleSchemeHandler: NSObject, WKURLSchemeHandler {
    private let resourcesRoot: URL
    private static let logFile = NSTemporaryDirectory() + "sjsj_mac_scheme.log"

    override init() {
        resourcesRoot = Bundle.main.resourceURL?.appendingPathComponent("ruffle")
            ?? URL(fileURLWithPath: "/nonexistent")
        super.init()
        Self.log("scheme handler init root=\(resourcesRoot.path) exists=\(FileManager.default.fileExists(atPath: resourcesRoot.path))")
    }

    private static func log(_ msg: String) {
        let line = "[\(Date().description)] \(msg)\n"
        if let data = line.data(using: .utf8),
           let fh = FileHandle(forWritingAtPath: logFile) {
            defer { try? fh.close() }
            _ = try? fh.seekToEnd()
            try? fh.write(contentsOf: data)
        } else {
            try? line.data(using: .utf8)?.write(to: URL(fileURLWithPath: logFile))
        }
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            Self.log("bad url")
            urlSchemeTask.didFailWithError(NSError(domain: "ruffle", code: 400))
            return
        }
        Self.log("GET \(url.absoluteString)")

        // maiyatang://ruffle/<file> → path "/<file>"
        var path = url.path
        if path.hasPrefix("/") { path.removeFirst() }
        if path.isEmpty {
            Self.log("empty path url=\(url.absoluteString)")
            urlSchemeTask.didFailWithError(NSError(domain: "ruffle", code: 404))
            return
        }

        var fileURL = resourcesRoot.appendingPathComponent(path)
        if !FileManager.default.fileExists(atPath: fileURL.path), path.hasPrefix("ruffle/") {
            fileURL = resourcesRoot.appendingPathComponent(String(path.dropFirst("ruffle/".count)))
        }

        guard fileURL.path.hasPrefix(resourcesRoot.path),
              let data = try? Data(contentsOf: fileURL) else {
            Self.log("404 path=\(path) resolved=\(fileURL.path)")
            let err = NSError(domain: NSURLErrorDomain, code: NSURLErrorFileDoesNotExist)
            urlSchemeTask.didFailWithError(err)
            return
        }

        var headers: [String: String] = [
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Methods": "GET, HEAD, OPTIONS",
            "Access-Control-Allow-Headers": "*",
            "Cache-Control": "max-age=86400",
            "Content-Length": "\(data.count)"
        ]
        if path.hasSuffix(".js") {
            headers["Content-Type"] = "application/javascript; charset=utf-8"
        } else if path.hasSuffix(".wasm") {
            headers["Content-Type"] = "application/wasm"
        } else if path.hasSuffix(".map") {
            headers["Content-Type"] = "application/json"
        } else {
            headers["Content-Type"] = "application/octet-stream"
        }

        Self.log("200 \(path) bytes=\(data.count) type=\(headers["Content-Type"] ?? "?")")

        let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: headers
        )!
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        Self.log("stop \(urlSchemeTask.request.url?.absoluteString ?? "?")")
    }
}
