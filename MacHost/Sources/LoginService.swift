import Foundation

struct PtloginResult {
    var ok: Bool = false
    var error: String?
    var cookies: [String: String] = [:]
}

enum LoginService {
    private static let ua = "Mozilla/5.0 (Windows NT 10.0; WOW64) AppleWebKit/537.36"

    static func invokePtlogin(username: String, password: String, completion: @escaping (PtloginResult) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let result = invokePtloginSync(username: username, password: password)
            DispatchQueue.main.async { completion(result) }
        }
    }

    static func invokePtloginSync(username: String, password: String) -> PtloginResult {
        var result = PtloginResult()

        guard let encPw = CryptoHelper.encryptAESForPtlogin(password) else {
            result.error = "password encryption failed"
            return result
        }

        let cookieStorage = HTTPCookieStorage.shared
        let session = URLSession.shared

        // GET loginFrame.do to initialize cookies
        if let url = URL(string: "http://ptlogin.4399.com/ptlogin/loginFrame.do?iframeid=stage_login&clientuin=0&clientkey=&pas=0&style=43&app=100&s_url=http%3A%2F%2Fsjsj.4399.com%2F&uin=&aid=100060014&pt_3rd_aid=0&ptredirect=4&havession=0&uinonetype=0&ptlang=2052&low_login_enable=1&partnerid=&pt_3rd_aid=0") {
            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.setValue(ua, forHTTPHeaderField: "User-Agent")
            req.timeoutInterval = 15
            let sem = DispatchSemaphore(value: 0)
            session.dataTask(with: req) { _, _, _ in sem.signal() }.resume()
            _ = sem.wait(timeout: .now() + 15)
        }

        Thread.sleep(forTimeInterval: 0.1)

        // POST login.do
        let redirectUrl = "http://ptlogin.4399.com/ptlogin/checkKidLoginUserCookie.do"
        let pairs: [String] = [
            "loginFrom=uframe",
            "postLoginHandler=default",
            "layoutSelfAdapting=true",
            "externalLogin=qq",
            "displayMode=popup",
            "layout=vertical",
            "bizId=1202000640",
            "appId=kid_sjsj",
            "gameId=",
            "redirectUrl=\(redirectUrl.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? redirectUrl)",
            "sessionId=",
            "mainDivId=embed_login_div",
            "includeFcmInfo=false",
            "level=8",
            "regLevel=8",
            "sec=1",
            "password=\(encPw.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? encPw)",
            "iframeId=stage_login",
            "username=\(username.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? username)",
            "autoLogin=on"
        ]
        let body = pairs.joined(separator: "&")

        guard let loginUrl = URL(string: "http://ptlogin.4399.com/ptlogin/login.do?v=1") else {
            result.error = "invalid login url"
            return result
        }

        var req = URLRequest(url: loginUrl)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue(ua, forHTTPHeaderField: "User-Agent")
        req.setValue("http://ptlogin.4399.com/ptlogin/loginFrame.do", forHTTPHeaderField: "Referer")
        req.httpBody = Data(body.utf8)
        req.timeoutInterval = 30

        let sem = DispatchSemaphore(value: 0)
        var html = ""
        var reqError: Error?

        session.dataTask(with: req) { data, _, error in
            if let data = data {
                html = String(data: data, encoding: .utf8) ?? ""
            }
            reqError = error
            sem.signal()
        }.resume()

        if sem.wait(timeout: .now() + 35) == .timedOut {
            result.error = "login timeout"
            return result
        }

        if let err = reqError {
            // URLSession may still return data with error (e.g. redirects disabled behavior differs); only fail if no html
            if html.isEmpty {
                result.error = "login request failed: \(err.localizedDescription)"
                return result
            }
        }

        // Collect cookies from multiple domains
        let domains = [
            "http://ptlogin.4399.com",
            "http://4399.com",
            "http://sjsj.4399.com",
            "http://ptlogin.3304399.net"
        ]
        for d in domains {
            guard let u = URL(string: d) else { continue }
            if let cookies = cookieStorage.cookies(for: u) {
                for c in cookies {
                    result.cookies[c.name] = c.value
                }
            }
        }

        if result.cookies["Pauth"] != nil || result.cookies["Uauth"] != nil || result.cookies["Xauth"] != nil {
            result.ok = true
        } else {
            result.ok = false
            result.error = "no auth cookies"
        }

        return result
    }
}
