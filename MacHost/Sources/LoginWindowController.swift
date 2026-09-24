import Cocoa

final class LoginWindowController: NSWindowController {
    private var accounts: [AccountInfo] = []
    private var gameWC: GameWindowController?

    // Controls
    private var userField: NSTextField!
    private var passField: NSSecureTextField!
    private var messageLabel: NSTextField!
    private var loginButton: NSButton!
    private var accountStack: NSStackView!
    private var scrollView: NSScrollView!

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 480),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "麦芽糖 - 登录"
        window.isReleasedWhenClosed = false
        self.init(window: window)
        window.center()
        accounts = AccountsStore.load()
        buildUI()
    }

    private func buildUI() {
        guard let content = window?.contentView else { return }
        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor(red: 13/255, green: 20/255, blue: 35/255, alpha: 1).cgColor

        let panelC = NSColor(red: 18/255, green: 28/255, blue: 48/255, alpha: 1)
        let gold = NSColor(red: 255/255, green: 210/255, blue: 90/255, alpha: 1)
        let textDim = NSColor(red: 110/255, green: 135/255, blue: 165/255, alpha: 1)

        // Title
        let title = NSTextField(labelWithString: "麦芽糖登录器 V1.0.0 (macOS)")
        title.font = .systemFont(ofSize: 14)
        title.textColor = textDim
        title.alignment = .center
        title.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(title)

        let sep = NSBox()
        sep.boxType = .separator
        sep.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(sep)

        // Left: saved accounts
        let leftPanel = NSView()
        leftPanel.wantsLayer = true
        leftPanel.layer?.backgroundColor = panelC.cgColor
        leftPanel.layer?.cornerRadius = 6
        leftPanel.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(leftPanel)

        let accTitle = NSTextField(labelWithString: "已保存账号")
        accTitle.font = .boldSystemFont(ofSize: 12)
        accTitle.textColor = textDim
        accTitle.alignment = .center
        accTitle.translatesAutoresizingMaskIntoConstraints = false
        leftPanel.addSubview(accTitle)

        scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        leftPanel.addSubview(scrollView)

        accountStack = NSStackView()
        accountStack.orientation = .vertical
        accountStack.spacing = 6
        accountStack.alignment = .leading
        accountStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = accountStack

        // Right: login form
        let rightPanel = NSView()
        rightPanel.wantsLayer = true
        rightPanel.layer?.backgroundColor = panelC.cgColor
        rightPanel.layer?.cornerRadius = 6
        rightPanel.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(rightPanel)

        let userLabel = NSTextField(labelWithString: "账号")
        userLabel.font = .systemFont(ofSize: 12)
        userLabel.textColor = textDim
        userLabel.translatesAutoresizingMaskIntoConstraints = false
        rightPanel.addSubview(userLabel)

        userField = NSTextField()
        userField.placeholderString = "4399 账号"
        userField.translatesAutoresizingMaskIntoConstraints = false
        rightPanel.addSubview(userField)

        let passLabel = NSTextField(labelWithString: "密码")
        passLabel.font = .systemFont(ofSize: 12)
        passLabel.textColor = textDim
        passLabel.translatesAutoresizingMaskIntoConstraints = false
        rightPanel.addSubview(passLabel)

        passField = NSSecureTextField()
        passField.placeholderString = "密码"
        passField.translatesAutoresizingMaskIntoConstraints = false
        rightPanel.addSubview(passField)

        loginButton = NSButton(title: "登 录", target: self, action: #selector(loginClicked))
        loginButton.bezelStyle = .rounded
        loginButton.wantsLayer = true
        loginButton.layer?.backgroundColor = gold.cgColor
        loginButton.contentTintColor = NSColor(red: 15/255, green: 20/255, blue: 30/255, alpha: 1)
        loginButton.font = .boldSystemFont(ofSize: 16)
        loginButton.translatesAutoresizingMaskIntoConstraints = false
        rightPanel.addSubview(loginButton)

        messageLabel = NSTextField(labelWithString: "")
        messageLabel.font = .systemFont(ofSize: 12)
        messageLabel.textColor = NSColor(red: 220/255, green: 80/255, blue: 80/255, alpha: 1)
        messageLabel.alignment = .center
        messageLabel.lineBreakMode = .byWordWrapping
        messageLabel.maximumNumberOfLines = 3
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        rightPanel.addSubview(messageLabel)

        let hint = NSTextField(labelWithString: "登录后自动进入游戏")
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = NSColor(red: 70/255, green: 95/255, blue: 125/255, alpha: 1)
        hint.alignment = .center
        hint.translatesAutoresizingMaskIntoConstraints = false
        rightPanel.addSubview(hint)

        let addButton = NSButton(title: "+ 添加账号", target: self, action: #selector(addAccountClicked))
        addButton.bezelStyle = .rounded
        addButton.translatesAutoresizingMaskIntoConstraints = false
        leftPanel.addSubview(addButton)

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: content.topAnchor, constant: 12),
            title.centerXAnchor.constraint(equalTo: content.centerXAnchor),

            sep.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 8),
            sep.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            sep.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),

            leftPanel.topAnchor.constraint(equalTo: sep.bottomAnchor, constant: 10),
            leftPanel.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            leftPanel.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12),
            leftPanel.widthAnchor.constraint(equalToConstant: 250),

            accTitle.topAnchor.constraint(equalTo: leftPanel.topAnchor, constant: 8),
            accTitle.centerXAnchor.constraint(equalTo: leftPanel.centerXAnchor),

            scrollView.topAnchor.constraint(equalTo: accTitle.bottomAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: leftPanel.leadingAnchor, constant: 8),
            scrollView.trailingAnchor.constraint(equalTo: leftPanel.trailingAnchor, constant: -8),
            scrollView.bottomAnchor.constraint(equalTo: addButton.topAnchor, constant: -8),

            addButton.bottomAnchor.constraint(equalTo: leftPanel.bottomAnchor, constant: -8),
            addButton.centerXAnchor.constraint(equalTo: leftPanel.centerXAnchor),
            addButton.widthAnchor.constraint(equalToConstant: 200),

            rightPanel.topAnchor.constraint(equalTo: sep.bottomAnchor, constant: 10),
            rightPanel.leadingAnchor.constraint(equalTo: leftPanel.trailingAnchor, constant: 12),
            rightPanel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            rightPanel.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12),

            userLabel.topAnchor.constraint(equalTo: rightPanel.topAnchor, constant: 40),
            userLabel.centerXAnchor.constraint(equalTo: rightPanel.centerXAnchor),

            userField.topAnchor.constraint(equalTo: userLabel.bottomAnchor, constant: 8),
            userField.centerXAnchor.constraint(equalTo: rightPanel.centerXAnchor),
            userField.widthAnchor.constraint(equalToConstant: 300),

            passLabel.topAnchor.constraint(equalTo: userField.bottomAnchor, constant: 16),
            passLabel.centerXAnchor.constraint(equalTo: rightPanel.centerXAnchor),

            passField.topAnchor.constraint(equalTo: passLabel.bottomAnchor, constant: 8),
            passField.centerXAnchor.constraint(equalTo: rightPanel.centerXAnchor),
            passField.widthAnchor.constraint(equalToConstant: 300),

            loginButton.topAnchor.constraint(equalTo: passField.bottomAnchor, constant: 24),
            loginButton.centerXAnchor.constraint(equalTo: rightPanel.centerXAnchor),
            loginButton.widthAnchor.constraint(equalToConstant: 300),
            loginButton.heightAnchor.constraint(equalToConstant: 40),

            messageLabel.topAnchor.constraint(equalTo: loginButton.bottomAnchor, constant: 14),
            messageLabel.centerXAnchor.constraint(equalTo: rightPanel.centerXAnchor),
            messageLabel.widthAnchor.constraint(equalToConstant: 320),

            hint.topAnchor.constraint(equalTo: messageLabel.bottomAnchor, constant: 8),
            hint.centerXAnchor.constraint(equalTo: rightPanel.centerXAnchor)
        ])

        passField.target = self
        passField.action = #selector(loginClicked)

        refreshAccountList()
    }

    private func refreshAccountList() {
        for v in accountStack.arrangedSubviews {
            accountStack.removeArrangedSubview(v)
            v.removeFromSuperview()
        }

        for acc in accounts {
            let display = acc.Note.isEmpty ? acc.Username : "\(acc.Note) (\(acc.Username))"
            let row = NSButton(title: display, target: self, action: #selector(accountRowClicked(_:)))
            row.tag = accounts.firstIndex(where: { $0.Username == acc.Username }) ?? -1
            row.bezelStyle = .smallSquare
            row.alignment = .left
            row.wantsLayer = true
            row.layer?.backgroundColor = NSColor(red: 20/255, green: 35/255, blue: 58/255, alpha: 1).cgColor
            row.contentTintColor = NSColor(red: 210/255, green: 220/255, blue: 235/255, alpha: 1)
            row.translatesAutoresizingMaskIntoConstraints = false
            row.widthAnchor.constraint(equalToConstant: 220).isActive = true
            row.heightAnchor.constraint(equalToConstant: 32).isActive = true

            let del = NSButton(title: "✕", target: self, action: #selector(deleteAccountClicked(_:)))
            del.tag = row.tag
            del.bezelStyle = .smallSquare
            del.contentTintColor = NSColor(red: 140/255, green: 70/255, blue: 70/255, alpha: 1)
            del.translatesAutoresizingMaskIntoConstraints = false
            del.widthAnchor.constraint(equalToConstant: 28).isActive = true

            let h = NSStackView(views: [row, del])
            h.orientation = .horizontal
            h.spacing = 4
            accountStack.addArrangedSubview(h)
        }
    }

    @objc private func accountRowClicked(_ sender: NSButton) {
        guard sender.tag >= 0 && sender.tag < accounts.count else { return }
        let acc = accounts[sender.tag]
        userField.stringValue = acc.Username
        passField.stringValue = acc.Password
        loginClicked()
    }

    @objc private func deleteAccountClicked(_ sender: NSButton) {
        guard sender.tag >= 0 && sender.tag < accounts.count else { return }
        accounts.remove(at: sender.tag)
        AccountsStore.save(accounts)
        refreshAccountList()
    }

    @objc private func addAccountClicked() {
        let alert = NSAlert()
        alert.messageText = "添加账号"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 8

        let u = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        u.placeholderString = "账号"
        let p = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        p.placeholderString = "密码"
        let n = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        n.placeholderString = "备注（可选）"

        stack.addArrangedSubview(u)
        stack.addArrangedSubview(p)
        stack.addArrangedSubview(n)
        alert.accessoryView = stack
        alert.window.initialFirstResponder = u

        if alert.runModal() == .alertFirstButtonReturn {
            let user = u.stringValue.trimmingCharacters(in: .whitespaces)
            let pass = p.stringValue
            let note = n.stringValue.trimmingCharacters(in: .whitespaces)
            guard !user.isEmpty, !pass.isEmpty else { return }
            if let idx = accounts.firstIndex(where: { $0.Username == user }) {
                accounts[idx].Password = pass
                accounts[idx].Note = note
            } else {
                accounts.append(AccountInfo(Username: user, Password: pass, Note: note))
            }
            AccountsStore.save(accounts)
            refreshAccountList()
        }
    }

    @objc private func loginClicked() {
        let user = userField.stringValue.trimmingCharacters(in: .whitespaces)
        let pass = passField.stringValue
        guard !user.isEmpty else {
            messageLabel.stringValue = "请输入账号"
            return
        }
        guard !pass.isEmpty else {
            messageLabel.stringValue = "请输入密码"
            return
        }

        loginButton.isEnabled = false
        messageLabel.textColor = NSColor(red: 110/255, green: 135/255, blue: 165/255, alpha: 1)
        messageLabel.stringValue = "登录中..."

        LoginService.invokePtlogin(username: user, password: pass) { [weak self] result in
            guard let self = self else { return }
            if result.ok {
                self.messageLabel.textColor = NSColor(red: 90/255, green: 200/255, blue: 120/255, alpha: 1)
                self.messageLabel.stringValue = "登录成功，进入游戏..."
                self.openGame(username: user, uid: user, cookies: result.cookies)
            } else {
                self.messageLabel.textColor = NSColor(red: 220/255, green: 80/255, blue: 80/255, alpha: 1)
                self.messageLabel.stringValue = "登录失败: \(result.error ?? "未知错误")"
                self.loginButton.isEnabled = true
            }
        }
    }

    private func openGame(username: String, uid: String, cookies: [String: String]) {
        let logPath = NSTemporaryDirectory() + "sjsj_mac_login_\(username).log"
        try? "[\(Date().description)] login ok openGame\n".data(using: .utf8)?
            .write(to: URL(fileURLWithPath: logPath))

        // If an old game window exists, close it first
        gameWC?.close()
        gameWC = nil

        let gameWC = GameWindowController(username: username, uid: uid, cookies: cookies)
        self.gameWC = gameWC
        gameWC.showWindow(nil)
        if let w = gameWC.window {
            w.center()
            w.makeKeyAndOrderFront(nil)
            w.orderFrontRegardless()
        }
        NSApp.activate(ignoringOtherApps: true)

        // Hide login only after the game window is up (avoids a blank desktop gap)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self else { return }
            if let gw = self.gameWC?.window, gw.isVisible {
                self.window?.orderOut(nil)
            } else {
                // Game window failed to show — keep login visible
                self.window?.makeKeyAndOrderFront(nil)
                self.messageLabel.stringValue = "游戏窗口未能显示，请重试"
                self.loginButton.isEnabled = true
            }
        }
    }
}
