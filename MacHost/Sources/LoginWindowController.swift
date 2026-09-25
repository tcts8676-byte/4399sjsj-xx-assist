import Cocoa

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

final class LoginWindowController: NSWindowController, NSTextFieldDelegate {
    private var accounts: [AccountInfo] = []

    // Controls
    private var userField: NSTextField!
    private var passField: NSSecureTextField!
    private var messageLabel: NSTextField!
    private var loginButton: NSButton!
    private var accountStack: NSStackView!
    private var stackContainer: NSView!
    private var scrollView: NSScrollView!
    private var leftPanel: NSView!
    private var rightPanel: NSView!
    private var addButton: NSButton!
    private var windowCountLabel: NSTextField!

    private var selectedIndex: Int?
    private var isLoggingIn = false

    // Palette
    private let bg = NSColor(red: 10/255, green: 14/255, blue: 24/255, alpha: 1)
    private let panel = NSColor(red: 18/255, green: 24/255, blue: 38/255, alpha: 1)
    private let rowBg = NSColor(red: 26/255, green: 34/255, blue: 50/255, alpha: 1)
    private let rowSelected = NSColor(red: 48/255, green: 66/255, blue: 96/255, alpha: 1)
    private let fieldBg = NSColor(red: 8/255, green: 12/255, blue: 20/255, alpha: 1)
    private let fieldBorder = NSColor(red: 42/255, green: 56/255, blue: 78/255, alpha: 1)
    private let gold = NSColor(red: 255/255, green: 200/255, blue: 70/255, alpha: 1)
    private let textMain = NSColor(red: 230/255, green: 236/255, blue: 245/255, alpha: 1)
    private let textDim = NSColor(red: 125/255, green: 145/255, blue: 175/255, alpha: 1)
    private let textFaint = NSColor(red: 75/255, green: 95/255, blue: 125/255, alpha: 1)
    private let green = NSColor(red: 80/255, green: 200/255, blue: 120/255, alpha: 1)
    private let red = NSColor(red: 235/255, green: 95/255, blue: 95/255, alpha: 1)

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 840, height: 560),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "麦芽糖 - 登录"
        window.isReleasedWhenClosed = false
        // Same level as game windows so login stays reachable above them
        // (activation order decides which is on top) while both float above
        // normal apps that would otherwise occlude the game.
        window.level = .floating
        self.init(window: window)
        window.center()
        accounts = AccountsStore.load()
        buildUI()
    }

    // MARK: - Theme helpers

    private func styleField(_ f: NSTextField) {
        f.focusRingType = .none
        f.isBordered = false
        f.isBezeled = false
        f.drawsBackground = true
        f.backgroundColor = fieldBg
        f.font = .systemFont(ofSize: 13)
        f.textColor = textMain
        f.wantsLayer = true
        f.layer?.backgroundColor = fieldBg.cgColor
        f.layer?.cornerRadius = 7
        f.layer?.borderColor = fieldBorder.cgColor
        f.layer?.borderWidth = 1
        // Cell must draw dark bg too (AppKit often paints over the layer)
        if let cell = f.cell as? NSTextFieldCell {
            cell.isEditable = true
            cell.isSelectable = true
            cell.isBordered = false
            cell.isBezeled = false
            cell.drawsBackground = true
            cell.backgroundColor = fieldBg
            cell.textColor = textMain
            cell.font = .systemFont(ofSize: 13)
            cell.wraps = false
            cell.lineBreakMode = .byTruncatingTail
            cell.placeholderAttributedString = NSAttributedString(
                string: f.placeholderString ?? "",
                attributes: [
                    .foregroundColor: textFaint,
                    .font: NSFont.systemFont(ofSize: 13)
                ]
            )
            // Horizontal text inset via cell titleFrame — approximate with lineBreak + padding
            if let fieldEditor = cell as NSTextFieldCell? {
                _ = fieldEditor
            }
        }
        // Left padding: wrap content via attributed placeholder is not enough;
        // use a wider text rect by adjusting cell via subclass-free hack:
        f.frame = f.frame // no-op; real padding applied after layout via cell
    }

    private func stylePrimaryButton(_ b: NSButton, height: CGFloat) {
        b.isBordered = false
        b.wantsLayer = true
        b.layer?.backgroundColor = gold.cgColor
        b.layer?.cornerRadius = 8
        b.contentTintColor = NSColor(red: 15/255, green: 18/255, blue: 28/255, alpha: 1)
        b.focusRingType = .none
        b.heightAnchor.constraint(equalToConstant: height).isActive = true
        // Hover-ish darker gold on highlight
        b.highlight(true)
    }

    private func showMessage(_ text: String, color: NSColor) {
        messageLabel.textColor = color
        messageLabel.stringValue = text
    }

    private func updateWindowCountLabel() {
        let n = GameWindowManager.shared.windows.count
        if n > 0 {
            windowCountLabel.stringValue = "已打开 \(n) 个游戏窗口 · 点击左侧其他账号继续多开"
            windowCountLabel.textColor = green
            windowCountLabel.isHidden = false
        } else {
            windowCountLabel.stringValue = ""
            windowCountLabel.isHidden = true
        }
    }

    // MARK: - Build

    private func buildUI() {
        guard let content = window?.contentView else { return }
        content.wantsLayer = true
        content.layer?.backgroundColor = bg.cgColor

        let title = NSTextField(labelWithString: "麦芽糖登录器")
        title.font = .systemFont(ofSize: 18, weight: .semibold)
        title.textColor = textMain
        title.alignment = .center
        title.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(title)

        let subtitle = NSTextField(labelWithString: "V1.0.0 · macOS · 多开支持")
        subtitle.font = .systemFont(ofSize: 11)
        subtitle.textColor = textFaint
        subtitle.alignment = .center
        subtitle.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(subtitle)

        // Left: accounts
        leftPanel = NSView()
        leftPanel.wantsLayer = true
        leftPanel.layer?.backgroundColor = panel.cgColor
        leftPanel.layer?.cornerRadius = 10
        leftPanel.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(leftPanel)

        let accTitle = NSTextField(labelWithString: "已保存账号")
        accTitle.font = .boldSystemFont(ofSize: 13)
        accTitle.textColor = textMain
        accTitle.alignment = .center
        accTitle.translatesAutoresizingMaskIntoConstraints = false
        leftPanel.addSubview(accTitle)

        let hintCount = NSTextField(labelWithString: "点击账号 = 立即用该账号登录")
        hintCount.font = .systemFont(ofSize: 10)
        hintCount.textColor = textFaint
        hintCount.alignment = .center
        hintCount.translatesAutoresizingMaskIntoConstraints = false
        leftPanel.addSubview(hintCount)

        scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        leftPanel.addSubview(scrollView)

        // Flipped documentView: stack lays out top-down (avoids bottom-pile)
        stackContainer = FlippedView()
        stackContainer.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = stackContainer

        accountStack = NSStackView()
        accountStack.orientation = .vertical
        accountStack.spacing = 6
        accountStack.alignment = .leading
        accountStack.distribution = .fill
        accountStack.translatesAutoresizingMaskIntoConstraints = false
        stackContainer.addSubview(accountStack)

        addButton = NSButton(title: "＋ 添加账号", target: self, action: #selector(addAccountClicked))
        addButton.isBordered = false
        addButton.wantsLayer = true
        addButton.layer?.backgroundColor = gold.cgColor
        addButton.layer?.cornerRadius = 8
        addButton.contentTintColor = NSColor(red: 15/255, green: 18/255, blue: 28/255, alpha: 1)
        addButton.font = .systemFont(ofSize: 13, weight: .medium)
        addButton.focusRingType = .none
        addButton.translatesAutoresizingMaskIntoConstraints = false
        leftPanel.addSubview(addButton)

        // Right: login form
        rightPanel = NSView()
        rightPanel.wantsLayer = true
        rightPanel.layer?.backgroundColor = panel.cgColor
        rightPanel.layer?.cornerRadius = 10
        rightPanel.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(rightPanel)

        let formTitle = NSTextField(labelWithString: "登录 4399 账号")
        formTitle.font = .systemFont(ofSize: 14, weight: .semibold)
        formTitle.textColor = textMain
        formTitle.alignment = .center
        formTitle.translatesAutoresizingMaskIntoConstraints = false

        let userLabel = NSTextField(labelWithString: "账号")
        userLabel.font = .systemFont(ofSize: 12, weight: .medium)
        userLabel.textColor = textDim
        userLabel.translatesAutoresizingMaskIntoConstraints = false

        userField = NSTextField()
        userField.placeholderString = "4399 账号"
        userField.delegate = self
        styleField(userField)
        userField.translatesAutoresizingMaskIntoConstraints = false

        let passLabel = NSTextField(labelWithString: "密码")
        passLabel.font = .systemFont(ofSize: 12, weight: .medium)
        passLabel.textColor = textDim
        passLabel.translatesAutoresizingMaskIntoConstraints = false

        passField = NSSecureTextField()
        passField.placeholderString = "密码"
        passField.delegate = self
        styleField(passField)
        passField.translatesAutoresizingMaskIntoConstraints = false

        loginButton = NSButton(title: "登  录", target: self, action: #selector(loginClicked))
        stylePrimaryButton(loginButton, height: 44)
        loginButton.font = .boldSystemFont(ofSize: 15)
        loginButton.translatesAutoresizingMaskIntoConstraints = false

        let userPair = NSStackView(views: [userLabel, userField])
        userPair.orientation = .vertical
        userPair.spacing = 6
        userPair.alignment = .leading
        userPair.translatesAutoresizingMaskIntoConstraints = false

        let passPair = NSStackView(views: [passLabel, passField])
        passPair.orientation = .vertical
        passPair.spacing = 6
        passPair.alignment = .leading
        passPair.translatesAutoresizingMaskIntoConstraints = false

        let formCol = NSStackView(views: [userPair, passPair, loginButton])
        formCol.orientation = .vertical
        formCol.spacing = 18
        formCol.alignment = .leading
        formCol.translatesAutoresizingMaskIntoConstraints = false

        messageLabel = NSTextField(labelWithString: "从左侧点击账号，或手动输入后登录")
        messageLabel.font = .systemFont(ofSize: 12)
        messageLabel.textColor = textDim
        messageLabel.alignment = .center
        messageLabel.lineBreakMode = .byWordWrapping
        messageLabel.maximumNumberOfLines = 3
        messageLabel.isEditable = false
        messageLabel.isSelectable = false
        messageLabel.translatesAutoresizingMaskIntoConstraints = false

        windowCountLabel = NSTextField(labelWithString: "")
        windowCountLabel.font = .systemFont(ofSize: 11)
        windowCountLabel.textColor = green
        windowCountLabel.alignment = .center
        windowCountLabel.lineBreakMode = .byWordWrapping
        windowCountLabel.maximumNumberOfLines = 2
        windowCountLabel.isSelectable = false
        windowCountLabel.isHidden = true
        windowCountLabel.translatesAutoresizingMaskIntoConstraints = false

        let hint = NSTextField(labelWithString: "登录后自动进入游戏 · 每个窗口独立账号 Cookie")
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = textFaint
        hint.alignment = .center
        hint.translatesAutoresizingMaskIntoConstraints = false

        // Centered vertical block on the right panel
        let rightStack = NSStackView(views: [formTitle, formCol, messageLabel, windowCountLabel, hint])
        rightStack.orientation = .vertical
        rightStack.alignment = .leading
        rightStack.distribution = .fill
        rightStack.spacing = 0
        rightStack.setCustomSpacing(32, after: formTitle)
        rightStack.setCustomSpacing(18, after: formCol)
        rightStack.setCustomSpacing(6, after: messageLabel)
        rightStack.setCustomSpacing(14, after: windowCountLabel)
        rightStack.translatesAutoresizingMaskIntoConstraints = false
        rightPanel.addSubview(rightStack)
        for v in rightStack.arrangedSubviews {
            v.widthAnchor.constraint(equalTo: rightStack.widthAnchor).isActive = true
        }

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: content.topAnchor, constant: 16),
            title.centerXAnchor.constraint(equalTo: content.centerXAnchor),

            subtitle.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 2),
            subtitle.centerXAnchor.constraint(equalTo: content.centerXAnchor),

            leftPanel.topAnchor.constraint(equalTo: subtitle.bottomAnchor, constant: 16),
            leftPanel.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            leftPanel.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -14),
            leftPanel.widthAnchor.constraint(equalToConstant: 280),

            accTitle.topAnchor.constraint(equalTo: leftPanel.topAnchor, constant: 14),
            accTitle.centerXAnchor.constraint(equalTo: leftPanel.centerXAnchor),

            hintCount.topAnchor.constraint(equalTo: accTitle.bottomAnchor, constant: 3),
            hintCount.centerXAnchor.constraint(equalTo: leftPanel.centerXAnchor),

            scrollView.topAnchor.constraint(equalTo: hintCount.bottomAnchor, constant: 12),
            scrollView.leadingAnchor.constraint(equalTo: leftPanel.leadingAnchor, constant: 12),
            scrollView.trailingAnchor.constraint(equalTo: leftPanel.trailingAnchor, constant: -12),
            scrollView.bottomAnchor.constraint(equalTo: addButton.topAnchor, constant: -10),

            addButton.bottomAnchor.constraint(equalTo: leftPanel.bottomAnchor, constant: -12),
            addButton.centerXAnchor.constraint(equalTo: leftPanel.centerXAnchor),
            addButton.widthAnchor.constraint(equalToConstant: 240),
            addButton.heightAnchor.constraint(equalToConstant: 36),

            rightPanel.topAnchor.constraint(equalTo: subtitle.bottomAnchor, constant: 16),
            rightPanel.leadingAnchor.constraint(equalTo: leftPanel.trailingAnchor, constant: 14),
            rightPanel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            rightPanel.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -14),

            rightStack.centerYAnchor.constraint(equalTo: rightPanel.centerYAnchor, constant: -8),
            rightStack.leadingAnchor.constraint(equalTo: rightPanel.leadingAnchor, constant: 48),
            rightStack.trailingAnchor.constraint(equalTo: rightPanel.trailingAnchor, constant: -48),
            rightStack.topAnchor.constraint(greaterThanOrEqualTo: rightPanel.topAnchor, constant: 24),
            rightStack.bottomAnchor.constraint(lessThanOrEqualTo: rightPanel.bottomAnchor, constant: -24),

            userField.widthAnchor.constraint(equalTo: formCol.widthAnchor),
            userField.heightAnchor.constraint(equalToConstant: 36),
            passField.widthAnchor.constraint(equalTo: formCol.widthAnchor),
            passField.heightAnchor.constraint(equalToConstant: 36),
            loginButton.widthAnchor.constraint(equalTo: formCol.widthAnchor),

            // Stack fills container from top
            stackContainer.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            accountStack.topAnchor.constraint(equalTo: stackContainer.topAnchor),
            accountStack.leadingAnchor.constraint(equalTo: stackContainer.leadingAnchor),
            accountStack.trailingAnchor.constraint(equalTo: stackContainer.trailingAnchor),
            accountStack.bottomAnchor.constraint(equalTo: stackContainer.bottomAnchor)
        ])

        passField.target = self
        passField.action = #selector(loginClicked)
        userField.target = self
        userField.action = #selector(loginClicked)

        refreshAccountList()
        updateWindowCountLabel()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(gameWindowDidClose),
            name: .gameWindowDidClose,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func gameWindowDidClose() {
        DispatchQueue.main.async { [weak self] in
            self?.updateWindowCountLabel()
        }
    }

    func controlTextDidChange(_ obj: Notification) {
        if let f = obj.object as? NSTextField, f === userField {
            selectedIndex = nil
            refreshAccountList()
        }
    }

    // MARK: - Account list

    private func refreshAccountList() {
        for v in accountStack.arrangedSubviews {
            accountStack.removeArrangedSubview(v)
            v.removeFromSuperview()
        }

        let rowWidth: CGFloat = 250

        if accounts.isEmpty {
            let empty = NSTextField(labelWithString: "暂无账号\n点击下方「添加账号」")
            empty.font = .systemFont(ofSize: 11)
            empty.textColor = textFaint
            empty.alignment = .center
            empty.isEditable = false
            empty.isSelectable = false
            empty.translatesAutoresizingMaskIntoConstraints = false
            empty.widthAnchor.constraint(equalToConstant: rowWidth).isActive = true
            empty.heightAnchor.constraint(equalToConstant: 52).isActive = true
            accountStack.addArrangedSubview(empty)
            return
        }

        for (idx, acc) in accounts.enumerated() {
            let selected = (selectedIndex == idx)

            // Custom row view for precise alignment of text + delete
            let row = NSView()
            row.wantsLayer = true
            row.layer?.backgroundColor = (selected ? rowSelected : rowBg).cgColor
            row.layer?.cornerRadius = 7
            row.layer?.borderColor = selected ? gold.cgColor : NSColor.clear.cgColor
            row.layer?.borderWidth = selected ? 1.5 : 0
            row.translatesAutoresizingMaskIntoConstraints = false
            row.widthAnchor.constraint(equalToConstant: rowWidth).isActive = true
            row.heightAnchor.constraint(equalToConstant: 44).isActive = true

            let title = acc.Note.isEmpty ? acc.Username : acc.Note
            let sub = acc.Note.isEmpty ? "" : acc.Username

            let nameLabel = NSTextField(labelWithString: title)
            nameLabel.font = .systemFont(ofSize: 12, weight: selected ? .semibold : .medium)
            nameLabel.textColor = selected ? gold : textMain
            nameLabel.lineBreakMode = .byTruncatingTail
            nameLabel.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(nameLabel)

            if sub.isEmpty {
                NSLayoutConstraint.activate([
                    nameLabel.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 10),
                    nameLabel.centerYAnchor.constraint(equalTo: row.centerYAnchor),
                    nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: row.trailingAnchor, constant: -36)
                ])
            } else {
                let userLabel = NSTextField(labelWithString: sub)
                userLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
                userLabel.textColor = textDim
                userLabel.lineBreakMode = .byTruncatingTail
                userLabel.translatesAutoresizingMaskIntoConstraints = false
                row.addSubview(userLabel)

                NSLayoutConstraint.activate([
                    nameLabel.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 10),
                    nameLabel.topAnchor.constraint(equalTo: row.topAnchor, constant: 6),
                    nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: row.trailingAnchor, constant: -36),

                    userLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
                    userLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 1),
                    userLabel.trailingAnchor.constraint(lessThanOrEqualTo: row.trailingAnchor, constant: -36),
                    userLabel.bottomAnchor.constraint(lessThanOrEqualTo: row.bottomAnchor, constant: -6)
                ])
            }

            // Click target: whole row (except delete). Empty title — avoid default "按钮".
            let click = NSButton(title: "", target: self, action: #selector(accountRowClicked(_:)))
            click.title = ""
            click.attributedTitle = NSAttributedString(string: "")
            click.isBordered = false
            click.setButtonType(.momentaryPushIn)
            click.wantsLayer = true
            click.layer?.backgroundColor = NSColor.clear.cgColor
            click.focusRingType = .none
            click.tag = idx
            click.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(click)
            NSLayoutConstraint.activate([
                click.leadingAnchor.constraint(equalTo: row.leadingAnchor),
                click.topAnchor.constraint(equalTo: row.topAnchor),
                click.trailingAnchor.constraint(equalTo: row.trailingAnchor),
                click.bottomAnchor.constraint(equalTo: row.bottomAnchor)
            ])
            // Put labels above click button
            row.addSubview(nameLabel, positioned: .above, relativeTo: click)
            if let ul = row.subviews.first(where: { $0 is NSTextField && $0 !== nameLabel && $0 !== click }) {
                row.addSubview(ul, positioned: .above, relativeTo: click)
            }

            let del = NSButton(title: "✕", target: self, action: #selector(deleteAccountClicked(_:)))
            del.tag = idx
            del.isBordered = false
            del.wantsLayer = true
            del.layer?.cornerRadius = 5
            del.layer?.backgroundColor = NSColor(red: 55/255, green: 30/255, blue: 34/255, alpha: 1).cgColor
            del.contentTintColor = red
            del.font = .systemFont(ofSize: 11, weight: .bold)
            del.focusRingType = .none
            del.translatesAutoresizingMaskIntoConstraints = false
            del.toolTip = "删除此账号"
            row.addSubview(del, positioned: .above, relativeTo: click)
            NSLayoutConstraint.activate([
                del.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -6),
                del.centerYAnchor.constraint(equalTo: row.centerYAnchor),
                del.widthAnchor.constraint(equalToConstant: 28),
                del.heightAnchor.constraint(equalToConstant: 28)
            ])

            accountStack.addArrangedSubview(row)
        }
    }

    // MARK: - Actions

    @objc private func accountRowClicked(_ sender: NSButton) {
        guard sender.tag >= 0 && sender.tag < accounts.count else { return }
        let acc = accounts[sender.tag]

        selectedIndex = sender.tag
        userField.stringValue = acc.Username
        passField.stringValue = acc.Password
        refreshAccountList()

        performLogin(user: acc.Username, pass: acc.Password)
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
            if selectedIndex == sender.tag {
                selectedIndex = nil
            } else if let s = selectedIndex, s > sender.tag {
                selectedIndex = s - 1
            }
            AccountsStore.save(accounts)
            refreshAccountList()
        }
    }

    @objc private func addAccountClicked() {
        let alert = NSAlert()
        alert.messageText = "添加账号"
        alert.informativeText = "保存多个账号，方便多开登录\n输入框支持粘贴（⌘V）"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")

        let container = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 130))

        let u = NSTextField(frame: NSRect(x: 0, y: 96, width: 320, height: 26))
        u.placeholderString = "账号（必填）"
        u.font = .systemFont(ofSize: 13)
        u.isEditable = true
        u.isSelectable = true

        let p = NSSecureTextField(frame: NSRect(x: 0, y: 54, width: 320, height: 26))
        p.placeholderString = "密码（必填）"
        p.font = .systemFont(ofSize: 13)
        p.isEditable = true
        p.isSelectable = true

        let n = NSTextField(frame: NSRect(x: 0, y: 12, width: 320, height: 26))
        n.placeholderString = "备注（可选）"
        n.font = .systemFont(ofSize: 13)
        n.isEditable = true
        n.isSelectable = true

        container.addSubview(u)
        container.addSubview(p)
        container.addSubview(n)

        alert.accessoryView = container
        alert.window.initialFirstResponder = u
        DispatchQueue.main.async {
            alert.window.makeFirstResponder(u)
        }

        if alert.runModal() == .alertFirstButtonReturn {
            let user = u.stringValue.trimmingCharacters(in: .whitespaces)
            let pass = p.stringValue
            let note = n.stringValue.trimmingCharacters(in: .whitespaces)
            guard !user.isEmpty else {
                showMessage("账号不能为空", color: red)
                return
            }
            guard !pass.isEmpty else {
                showMessage("密码不能为空", color: red)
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
                showMessage("已保存账号，共 \(accounts.count) 个", color: green)
            } else {
                showMessage("保存失败：无写入权限", color: red)
            }
        }
    }

    @objc private func loginClicked() {
        let user = userField.stringValue.trimmingCharacters(in: .whitespaces)
        let pass = passField.stringValue
        guard !user.isEmpty else {
            showMessage("请输入账号", color: red)
            return
        }
        guard !pass.isEmpty else {
            showMessage("请输入密码", color: red)
            return
        }
        if selectedIndex == nil,
           let idx = accounts.firstIndex(where: { $0.Username == user }) {
            selectedIndex = idx
            refreshAccountList()
        }
        performLogin(user: user, pass: pass)
    }

    private func performLogin(user: String, pass: String) {
        guard !isLoggingIn else { return }
        isLoggingIn = true
        loginButton.isEnabled = false
        loginButton.alphaValue = 0.6
        showMessage("正在登录 \(user) ...", color: textDim)

        LoginService.invokePtlogin(username: user, password: pass) { [weak self] result in
            guard let self = self else { return }
            self.isLoggingIn = false
            self.loginButton.isEnabled = true
            self.loginButton.alphaValue = 1.0
            if result.ok {
                self.showMessage("登录成功：\(user)，正在进入游戏...", color: self.green)
                self.openGame(username: user, uid: user, cookies: result.cookies)
            } else {
                self.showMessage("登录失败 (\(user)): \(result.error ?? "未知错误")", color: self.red)
            }
        }
    }

    private func openGame(username: String, uid: String, cookies: [String: String]) {
        let logPath = NSTemporaryDirectory() + "sjsj_mac_login_\(username).log"
        try? "[\(Date().description)] login ok openGame user=\(username)\n".data(using: .utf8)?
            .write(to: URL(fileURLWithPath: logPath))

        let gameWC = GameWindowManager.shared.open(
            username: username,
            uid: uid,
            cookies: cookies
        )
        let openedOk = gameWC.window?.isVisible == true

        loginButton.isEnabled = true
        let count = GameWindowManager.shared.windows.count
        showMessage("已打开 \(count) 个游戏窗口，点击左侧其他账号可继续多开", color: green)
        updateWindowCountLabel()

        passField.stringValue = ""
        DispatchQueue.main.async { [weak self] in
            self?.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            if !openedOk {
                self?.showMessage("游戏窗口未能显示，请重试", color: self?.red ?? .red)
            }
        }
    }
}
