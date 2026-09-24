import Foundation

struct AccountInfo: Codable {
    var Username: String = ""
    var Password: String = ""
    var Note: String = ""
}

enum AccountsStore {
    /// Prefer Application Support (always writable); fall back to bundle for seed data.
    private static var candidates: [String] {
        var paths: [String] = []
        if let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first {
            let dir = appSupport.appendingPathComponent("麦芽糖登录器", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            paths.append(dir.appendingPathComponent("accounts.json").path)
        }
        paths.append(Bundle.main.bundlePath + "/Contents/Resources/accounts.json")
        return paths
    }

    static var accountsFile: String {
        // Prefer an existing writable file
        for p in candidates {
            if FileManager.default.fileExists(atPath: p),
               FileManager.default.isWritableFile(atPath: p) {
                return p
            }
        }
        return candidates[0]
    }

    static func load() -> [AccountInfo] {
        for p in candidates {
            if let data = FileManager.default.contents(atPath: p),
               let list = try? JSONDecoder().decode([AccountInfo].self, from: data),
               !list.isEmpty {
                return list
            }
        }
        return []
    }

    @discardableResult
    static func save(_ accounts: [AccountInfo]) -> Bool {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? enc.encode(accounts) else { return false }

        // Try Application Support first
        for p in candidates {
            do {
                try data.write(to: URL(fileURLWithPath: p), options: .atomic)
                // Migrate: if we wrote App Support, also refresh bundle seed when possible
                return true
            } catch {
                continue
            }
        }
        NSLog("save accounts failed for all paths")
        return false
    }
}
