import Foundation

struct AccountInfo: Codable {
    var Username: String = ""
    var Password: String = ""
    var Note: String = ""
}

enum AccountsStore {
    static var accountsFile: String {
        Bundle.main.bundlePath + "/Contents/Resources/accounts.json"
    }

    static func load() -> [AccountInfo] {
        guard let data = FileManager.default.contents(atPath: accountsFile) else { return [] }
        return (try? JSONDecoder().decode([AccountInfo].self, from: data)) ?? []
    }

    static func save(_ accounts: [AccountInfo]) {
        do {
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try enc.encode(accounts)
            try data.write(to: URL(fileURLWithPath: accountsFile))
        } catch {
            NSLog("save accounts failed: \(error)")
        }
    }
}
