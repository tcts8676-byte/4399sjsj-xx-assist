import Cocoa

final class LoginWindowController: NSWindowController {
    private var accounts: [AccountInfo] = []

    // Controls
    private var userField: NSTextField!
    private var passField: NSSecureTextField!
    private var messageLabel: NSTextField!
    private var loginButton: NSButton!
    private var accountStack: NSStackView!
    private var scrollView: NSScrollView!
    private var leftPanel: NSView!
    private var rightPanel: NSView!
    private var addButton: NSButton!

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 780, height: 520),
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
        leftPanel = NSView()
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

        let hintCount = NSTextField(labelWithString: "点击账号可快速登录")
        hintCount.font = .systemFont(ofSize: 10)
        hintCount.textColor = NSColor(red: 70/255, green: 95/255, blue: 125/255, alpha: 1)
        hintCount.alignment = .center
        hintCount.translatesAutoresizingMaskIntoConstraints = false
        leftPanel.addSubview(hintCount)

        scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.autohidesScrollers = false
        leftPanel.addSubview(scrollView)

        accountStack = NSStackView()
        accountStack.orientation = .vertical
        accountStack.spacing = 6
        accountStack.alignment = .centerX
        accountStack.distribution = .fill
        accountStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = accountStack

        addButton = NSButton(title: "+ 添加账号", target: self, action: #selector(addAccountClicked))
        addButton.bezelStyle = .rounded
        addButton.wantsLayer = true
        addButton.layer?.backgroundColor = gold.cgColor
        addButton.contentTintColor = NSColor(red: 15/255, green: 20/255, blue: 30/255, alpha: 1)
        addButton.font = .systemFont(ofSize: 13)
        addButton.translatesAutoresizingMaskIntoConstraints = false
        leftPanel.addSubview(addButton)

        // Right: login form
        rightPanel = NSView()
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
        messageLabel.isEditable = false
        messageLabel.isSelectable = false
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        rightPanel.addSubview(messageLabel)

        let hint = NSTextField(labelWithString: "登录后自动进入游戏 · 支持多开")
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = NSColor(red: 70/255, green: 95/255, blue: 125/255, alpha: 1)
        hint.alignment = .center
        hint.translatesAutoresizingMaskIntoConstraints = false
        rightPanel.addSubview(hint)

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: content.topAnchor, constant: 12),
            title.centerXAnchor.constraint(equalTo: content.centerXAnchor),

            sep.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 8),
            sep.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            sep.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),

            leftPanel.topAnchor.constraint(equalTo: sep.bottomAnchor, constant: 10),
            leftPanel.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            leftPanel.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12),
            leftPanel.widthAnchor.constraint(equalToConstant: 260),

            accTitle.topAnchor.constraint(equalTo: leftPanel.topAnchor, constant: 10),
            accTitle.centerXAnchor.constraint(equalTo: leftPanel.centerXAnchor),
            accTitle.leadingAnchor.constraint(greaterThanOrEqualTo: leftPanel.leadingAnchor, constant: 8),
            accTitle.trailingAnchor.constraint(lessThanOrEqualTo: leftPanel.trailingAnchor, constant: -8),

            hintCount.topAnchor.constraint(equalTo: accTitle.bottomAnchor, constant: 2),
            hintCount.centerXAnchor.constraint(equalTo: leftPanel.centerXAnchor),

            scrollView.topAnchor.constraint(equalTo: hintCount.bottomAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: leftPanel.leadingAnchor, constant: 10),
            scrollView.trailingAnchor.constraint(equalTo: leftPanel.trailingAnchor, constant: -10),
            scrollView.bottomAnchor.constraint(equalTo: addButton.topAnchor, constant: -8),

            addButton.bottomAnchor.constraint(equalTo: leftPanel.bottomAnchor, constant: -10),
            addButton.centerXAnchor.constraint(equalTo: leftPanel.centerXAnchor),
            addButton.widthAnchor.constraint(equalToConstant: 220),
            addButton.heightAnchor.constraint(equalToConstant: 32),

            rightPanel.topAnchor.constraint(equalTo: sep.bottomAnchor, constant: 10),
            rightPanel.leadingAnchor.constraint(equalTo: leftPanel.trailingAnchor, constant: 12),
            rightPanel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            rightPanel.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12),

            userLabel.topAnchor.constraint(equalTo: rightPanel.topAnchor, constant: 36),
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
            messageLabel.leadingAnchor.constraint(greaterThanOrEqualTo: rightPanel.leadingAnchor, constant: 12),
            messageLabel.trailingAnchor.constraint(lessThanOrEqualTo: rightPanel.trailingAnchor, constant: -12),

            hint.topAnchor.constraint(equalTo: messageLabel.bottomAnchor, constant: 8),
            hint.centerXAnchor.constraint(equalTo: rightPanel.centerXAnchor)
        ])

        passField.target = self
        passField.action = #selector(loginClicked)
        userField.target = self
        userField.action = #selector(loginClicked)

        refreshAccountList()
    }

    // MARK: - Account list

    private func refreshAccountList() {
        for v in accountStack.arrangedSubviews {
            accountStack.removeArrangedSubview(v)
            v.removeFromSuperview()
        }

        // Left panel content width: 260 - 10 - 10 padding
        let rowWidth: CGFloat = 240

        if accounts.isEmpty {
            let empty = NSTextField(labelWithString: "暂无账号\n点击下方按钮添加")
            empty.font = .systemFont(ofSize: 11)
            empty.textColor = NSColor(red: 70/255, green: 95/255, blue: 125/255, alpha: 1)
            empty.alignment = .center
            empty.isEditable = false
            empty.isSelectable = false
            empty.translatesAutoresizingMaskIntoConstraints = false
            empty.widthAnchor.constraint(equalToConstant: rowWidth).isActive = true
            empty.heightAnchor.constraint(equalToConstant: 48).isActive = true
            accountStack.addArrangedSubview(empty)
            return
        }

        for (idx, acc) in accounts.enumerated() {
            let display = acc.Note.isEmpty ? acc.Username : "\(acc.Note) (\(acc.Username))"

            let row = NSButton(title: display, target: self, action: #selector(accountRowClicked(_:)))
            row.tag = idx
            row.bezelStyle = .regularSquare
            row.isBordered = false
            row.alignment = .left
            row.wantsLayer = true
            row.layer?.backgroundColor = NSColor(red: 20/255, green: 35/255, blue: 58/255, alpha: 1).cgColor
            row.layer?.cornerRadius = 4
            row.contentTintColor = NSColor(red: 210/255, green: 220/255, blue: 235/255, alpha: 1)
            row.font = .systemFont(ofSize: 12)
            row.translatesAutoresizingMaskIntoConstraints = false
            row.setContentHuggingPriority(.defaultLow, for: .horizontal)
            row.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            row.heightAnchor.constraint(equalToConstant: 34).isActive = true

            let del = NSButton(title: "✕", target: self, action: #selector(deleteAccountClicked(_:)))
            del.tag = idx
            del.bezelStyle = .regularSquare
            del.isBordered = false
            del.wantsLayer = true
            del.layer?.cornerRadius = 4
            del.layer?.backgroundColor = NSColor(red: 55/255, green: 30/255, blue: 35/255, alpha: 1).cgColor
            del.contentTintColor = NSColor(red: 230/255, green: 120/255, blue: 120/255, alpha: 1)
            del.font = .systemFont(ofSize: 12)
            del.translatesAutoresizingMaskIntoConstraints = false
            del.widthAnchor.constraint(equalToConstant: 30).isActive = true
            del.heightAnchor.constraint(equalToConstant: 34).isActive = true

            let h = NSStackView(views: [row, del])
            h.orientation = .horizontal
            h.spacing = 4
            h.alignment = .centerY
            h.translatesAutoresizingMaskIntoConstraints = false
            h.widthAnchor.constraint(equalToConstant: rowWidth).isActive = true
            h.heightAnchor.constraint(equalToConstant: 34).isActive = true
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
        let acc = accounts[sender.tag]
        let alert = NSAlert()
        alert.messageText = "删除账号"
        alert.informativeText = "确定删除 \(acc.Note.isEmpty ? acc.Username : acc.Note) 吗？"
        alert.addButton(withTitle: "删除")
        alert.addButton(withTitle: "取消")
        if alert.runModal() == .alertFirstButtonReturn {
            accounts.remove(at: sender.tag)
            AccountsStore.save(accounts)
            refreshAccountList()
        }
    }

    @objc private func addAccountClicked() {
        let alert = NSAlert()
        alert.messageText = "添加账号"
        alert.informativeText = "保存多个账号，方便多开登录"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")

        // Pure frame layout — Auto Layout inside NSAlert.accessoryView collapses fields
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 118))

        let u = NSTextField(frame: NSRect(x: 0, y: 88, width: 300, height: 26))
        u.placeholderString = "账号（必填）"
        u.font = .systemFont(ofSize: 13)

        let p = NSSecureTextField(frame: NSRect(x: 0, y: 46, width: 300, height: 26))
        p.placeholderString = "密码（必填）"
        p.font = .systemFont(ofSize: 13)

        let n = NSTextField(frame: NSRect(x: 0, y: 4, width: 300, height: 26))
        n.placeholderString = "备注（可选）"
        n.font = .systemFont(ofSize: 13)

        container.addSubview(u)
        container.addSubview(p)
        container.addSubview(n)

        alert.accessoryView = container
        alert.window.initialFirstResponder = u

        if alert.runModal() == .alertFirstButtonReturn {
            let user = u.stringValue.trimmingCharacters(in: .whitespaces)
            let pass = p.stringValue
            let note = n.stringValue.trimmingCharacters(in: .whitespaces)
            guard !user.isEmpty else {
                messageLabel.textColor = NSColor(red: 220/255, green: 80/255, blue: 80/255, alpha: 1)
                messageLabel.stringValue = "账号不能为空"
                return
            }
            guard !pass.isEmpty else {
                messageLabel.textColor = NSColor(red: 220/255, green: 80/255, blue: 80/255, alpha: 1)
                messageLabel.stringValue = "密码不能为空"
                return
            }
            if let idx = accounts.firstIndex(where: { $0.Username == user }) {
                accounts[idx].Password = pass
                accounts[idx].Note = note
            } else {
                accounts.append(AccountInfo(Username: user, Password: pass, Note: note))
            }
            if AccountsStore.save(accounts) {
                refreshAccountList()
                messageLabel.textColor = NSColor(red: 90/255, green: 200/255, blue: 120/255, alpha: 1)
                messageLabel.stringValue = "已保存账号，共 \(accounts.count) 个"
            } else {
                messageLabel.textColor = NSColor(red: 220/255, green: 80/255, blue: 80/255, alpha: 1)
                messageLabel.stringValue = "保存失败：无写入权限"
            }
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

        let gameWC = GameWindowManager.shared.open(
            username: username,
            uid: uid,
            cookies: cookies
        )
        let openedOk = gameWC.window?.isVisible == true

        loginButton.isEnabled = true
        messageLabel.textColor = NSColor(red: 90/255, green: 200/255, blue: 120/255, alpha: 1)
        let count = GameWindowManager.shared.windows.count
        messageLabel.stringValue = "已打开 \(count) 个游戏窗口，可继续登录其他账号多开"

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self else { return }
            if openedOk {
                self.window?.orderOut(nil)
            } else {
                self.window?.makeKeyAndOrderFront(nil)
                self.messageLabel.stringValue = "游戏窗口未能显示，请重试"
                self.loginButton.isEnabled = true
            }
        }
    }
}
