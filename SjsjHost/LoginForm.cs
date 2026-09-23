using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Threading;
using System.Windows.Forms;

namespace SjsjHost
{
    public class LoginForm : Form
    {
        private TextBox _txtUser;
        private TextBox _txtPass;
        private Button _btnLogin;
        private Label _lblMsg;
        private Panel _accountPanel;
        private Panel _loginPanel;
        private Panel _addPanel;

        private TextBox _txtAddUser;
        private TextBox _txtAddPass;
        private TextBox _txtAddNote;
        private Button _btnAddSave;
        private Button _btnAddCancel;
        private Label _lblAddMsg;

        private List<AccountInfo> _accounts = new List<AccountInfo>();
        private string _accountsFile;

        public string Username { get; private set; }
        public string Password { get; private set; }
        public bool LoginSuccess { get; private set; }
        public Dictionary<string, string> Cookies { get; private set; }

        public LoginForm()
        {
            _accountsFile = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "accounts.json");
            LoadAccounts();
            InitializeComponent();
            RefreshAccountList();
        }

        private class AccountInfo
        {
            public string Username { get; set; } = "";
            public string Password { get; set; } = "";
            public string Note { get; set; } = "";
        }

        private void LoadAccounts()
        {
            try
            {
                if (File.Exists(_accountsFile))
                {
                    string json = File.ReadAllText(_accountsFile);
                    _accounts = JsonSerializer.Deserialize<List<AccountInfo>>(json) ?? new List<AccountInfo>();
                }
            }
            catch { _accounts = new List<AccountInfo>(); }
        }

        private void SaveAccounts()
        {
            try
            {
                string json = JsonSerializer.Serialize(_accounts, new JsonSerializerOptions { WriteIndented = true });
                File.WriteAllText(_accountsFile, json);
            }
            catch { }
        }

        private static readonly Color CBg = Color.FromArgb(13, 20, 35);
        private static readonly Color CPanel = Color.FromArgb(18, 28, 48);
        private static readonly Color CPanelBorder = Color.FromArgb(35, 55, 80);
        private static readonly Color CInput = Color.FromArgb(10, 20, 40);
        private static readonly Color CInputBorder = Color.FromArgb(40, 65, 95);
        private static readonly Color CText = Color.FromArgb(210, 220, 235);
        private static readonly Color CTextDim = Color.FromArgb(110, 135, 165);
        private static readonly Color CGold = Color.FromArgb(255, 210, 90);
        private static readonly Color CGoldDark = Color.FromArgb(200, 165, 50);
        private static readonly Color CDanger = Color.FromArgb(220, 80, 80);
        private static readonly Color CItemBg = Color.FromArgb(20, 35, 58);
        private static readonly Color CItemHover = Color.FromArgb(28, 48, 78);

        private void InitializeComponent()
        {
            this.Text = "\u9EA6\u82BD\u7CD6 - \u767B\u5F55";
            this.FormBorderStyle = FormBorderStyle.FixedDialog;
            this.MaximizeBox = false;
            this.MinimizeBox = false;
            this.StartPosition = FormStartPosition.CenterScreen;
            this.ClientSize = new Size(760, 480);
            this.BackColor = CBg;
            this.Font = new Font("Microsoft YaHei", 9f);

            try
            {
                var icon = FlashHelper.LoadIconFromResource();
                if (icon != null) this.Icon = icon;
            }
            catch { }

            var lblVersion = new Label
            {
                Text = "\u9EA6\u82BD\u7CD6\u767B\u9646\u5668 V0.0.1",
                Font = new Font("Microsoft YaHei", 11f),
                ForeColor = CTextDim,
                BackColor = Color.Transparent,
                AutoSize = false,
                Width = 760,
                Height = 30,
                TextAlign = ContentAlignment.MiddleCenter,
                Location = new Point(0, 10)
            };
            this.Controls.Add(lblVersion);

            var sep = new Panel
            {
                Height = 1,
                BackColor = CPanelBorder,
                Width = 740,
                Location = new Point(10, 42)
            };
            this.Controls.Add(sep);

            _accountPanel = new Panel
            {
                Size = new Size(250, 420),
                Location = new Point(10, 52),
                BackColor = CPanel,
                BorderStyle = BorderStyle.None,
                AutoScroll = true,
                AutoScrollMinSize = new Size(0, 0),
                Padding = new Padding(0)
            };
            _accountPanel.Scroll += (s, e) => { ((Panel)s).HorizontalScroll.Value = 0; };
            this.Controls.Add(_accountPanel);

            DrawRoundedPanel(_accountPanel, 6);

            var lblAccounts = new Label
            {
                Text = "\u5DF2\u4FDD\u5B58\u8D26\u53F7",
                Font = new Font("Microsoft YaHei", 8.5f, FontStyle.Bold),
                ForeColor = CTextDim,
                BackColor = CPanel,
                AutoSize = false,
                Width = 250,
                Height = 28,
                TextAlign = ContentAlignment.MiddleCenter,
                Location = new Point(0, 0)
            };
            _accountPanel.Controls.Add(lblAccounts);

            _loginPanel = new Panel
            {
                Size = new Size(480, 420),
                Location = new Point(270, 52),
                BackColor = CPanel,
                BorderStyle = BorderStyle.None
            };
            this.Controls.Add(_loginPanel);
            DrawRoundedPanel(_loginPanel, 6);

            var lblUser = new Label
            {
                Text = "\u8D26\u53F7",
                Font = new Font("Microsoft YaHei", 8.5f),
                ForeColor = CTextDim,
                BackColor = Color.Transparent,
                AutoSize = true,
                Location = new Point(90, 30)
            };
            _loginPanel.Controls.Add(lblUser);

            _txtUser = new TextBox
            {
                Font = new Font("Microsoft YaHei", 11f),
                BackColor = CInput,
                ForeColor = CText,
                BorderStyle = BorderStyle.FixedSingle,
                Width = 300,
                Height = 30,
                Location = new Point(90, 50)
            };
            _loginPanel.Controls.Add(_txtUser);

            var lblPass = new Label
            {
                Text = "\u5BC6\u7801",
                Font = new Font("Microsoft YaHei", 8.5f),
                ForeColor = CTextDim,
                BackColor = Color.Transparent,
                AutoSize = true,
                Location = new Point(90, 90)
            };
            _loginPanel.Controls.Add(lblPass);

            _txtPass = new TextBox
            {
                Font = new Font("Microsoft YaHei", 11f),
                BackColor = CInput,
                ForeColor = CText,
                BorderStyle = BorderStyle.FixedSingle,
                Width = 300,
                Height = 30,
                Location = new Point(90, 110),
                UseSystemPasswordChar = true
            };
            _loginPanel.Controls.Add(_txtPass);

            _btnLogin = new Button
            {
                Text = "\u767B\u5F55",
                Font = new Font("Microsoft YaHei", 12f, FontStyle.Bold),
                BackColor = CGold,
                ForeColor = Color.FromArgb(15, 20, 30),
                FlatStyle = FlatStyle.Flat,
                Width = 300,
                Height = 40,
                Location = new Point(90, 165),
                Cursor = Cursors.Hand
            };
            _btnLogin.FlatAppearance.BorderSize = 0;
            _btnLogin.Click += BtnLogin_Click;
            _loginPanel.Controls.Add(_btnLogin);

            _lblMsg = new Label
            {
                Text = "",
                Font = new Font("Microsoft YaHei", 9f),
                ForeColor = CDanger,
                BackColor = Color.Transparent,
                AutoSize = false,
                Width = 300,
                Height = 20,
                TextAlign = ContentAlignment.MiddleCenter,
                Location = new Point(90, 215)
            };
            _loginPanel.Controls.Add(_lblMsg);

            var lblHint = new Label
            {
                Text = "\u767B\u5F55\u540E\u81EA\u52A8\u8FDB\u5165\u6E38\u620F",
                Font = new Font("Microsoft YaHei", 8f),
                ForeColor = Color.FromArgb(70, 95, 125),
                BackColor = Color.Transparent,
                AutoSize = false,
                Width = 300,
                Height = 16,
                TextAlign = ContentAlignment.MiddleCenter,
                Location = new Point(90, 240)
            };
            _loginPanel.Controls.Add(lblHint);

            _addPanel = new Panel
            {
                Size = new Size(480, 420),
                Location = new Point(270, 52),
                BackColor = CPanel,
                BorderStyle = BorderStyle.None,
                Visible = false
            };
            this.Controls.Add(_addPanel);
            DrawRoundedPanel(_addPanel, 6);

            var lblAddTitle = new Label
            {
                Text = "\u6DFB\u52A0\u8D26\u53F7",
                Font = new Font("Microsoft YaHei", 11f, FontStyle.Bold),
                ForeColor = CGold,
                BackColor = Color.Transparent,
                AutoSize = false,
                Width = 480,
                Height = 30,
                TextAlign = ContentAlignment.MiddleCenter,
                Location = new Point(0, 20)
            };
            _addPanel.Controls.Add(lblAddTitle);

            var lblAddUser = new Label
            {
                Text = "\u8D26\u53F7",
                Font = new Font("Microsoft YaHei", 8.5f),
                ForeColor = CTextDim,
                BackColor = Color.Transparent,
                AutoSize = true,
                Location = new Point(90, 60)
            };
            _addPanel.Controls.Add(lblAddUser);

            _txtAddUser = new TextBox
            {
                Font = new Font("Microsoft YaHei", 11f),
                BackColor = CInput,
                ForeColor = CText,
                BorderStyle = BorderStyle.FixedSingle,
                Width = 300,
                Height = 30,
                Location = new Point(90, 80)
            };
            _addPanel.Controls.Add(_txtAddUser);

            var lblAddPass = new Label
            {
                Text = "\u5BC6\u7801",
                Font = new Font("Microsoft YaHei", 8.5f),
                ForeColor = CTextDim,
                BackColor = Color.Transparent,
                AutoSize = true,
                Location = new Point(90, 120)
            };
            _addPanel.Controls.Add(lblAddPass);

            _txtAddPass = new TextBox
            {
                Font = new Font("Microsoft YaHei", 11f),
                BackColor = CInput,
                ForeColor = CText,
                BorderStyle = BorderStyle.FixedSingle,
                Width = 300,
                Height = 30,
                Location = new Point(90, 140),
                UseSystemPasswordChar = true
            };
            _addPanel.Controls.Add(_txtAddPass);

            var lblAddNote = new Label
            {
                Text = "\u5907\u6CE8 (\u53EF\u9009)",
                Font = new Font("Microsoft YaHei", 8.5f),
                ForeColor = CTextDim,
                BackColor = Color.Transparent,
                AutoSize = true,
                Location = new Point(90, 180)
            };
            _addPanel.Controls.Add(lblAddNote);

            _txtAddNote = new TextBox
            {
                Font = new Font("Microsoft YaHei", 11f),
                BackColor = CInput,
                ForeColor = CText,
                BorderStyle = BorderStyle.FixedSingle,
                Width = 300,
                Height = 30,
                Location = new Point(90, 200)
            };
            _addPanel.Controls.Add(_txtAddNote);

            _btnAddSave = new Button
            {
                Text = "\u4FDD\u5B58",
                Font = new Font("Microsoft YaHei", 11f, FontStyle.Bold),
                BackColor = CGold,
                ForeColor = Color.FromArgb(15, 20, 30),
                FlatStyle = FlatStyle.Flat,
                Width = 140,
                Height = 36,
                Location = new Point(90, 255),
                Cursor = Cursors.Hand
            };
            _btnAddSave.FlatAppearance.BorderSize = 0;
            _btnAddSave.Click += BtnAddSave_Click;
            _addPanel.Controls.Add(_btnAddSave);

            _btnAddCancel = new Button
            {
                Text = "\u53D6\u6D88",
                Font = new Font("Microsoft YaHei", 11f, FontStyle.Bold),
                BackColor = Color.FromArgb(50, 60, 75),
                ForeColor = CTextDim,
                FlatStyle = FlatStyle.Flat,
                Width = 140,
                Height = 36,
                Location = new Point(250, 255),
                Cursor = Cursors.Hand
            };
            _btnAddCancel.FlatAppearance.BorderSize = 0;
            _btnAddCancel.Click += (s, e) => { ShowLoginPanel(); };
            _addPanel.Controls.Add(_btnAddCancel);

            _lblAddMsg = new Label
            {
                Text = "",
                Font = new Font("Microsoft YaHei", 9f),
                ForeColor = CDanger,
                BackColor = Color.Transparent,
                AutoSize = false,
                Width = 300,
                Height = 20,
                TextAlign = ContentAlignment.MiddleCenter,
                Location = new Point(90, 300)
            };
            _addPanel.Controls.Add(_lblAddMsg);

            _txtPass.KeyDown += TxtPass_KeyDown;
            _txtUser.KeyDown += TxtUser_KeyDown;
            this.AcceptButton = _btnLogin;
        }

        private void DrawRoundedPanel(Panel p, int radius)
        {
            p.Paint += (s, e) =>
            {
                e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
                using (var path = new GraphicsPath())
                {
                    int d = radius * 2;
                    path.AddArc(0, 0, d, d, 180, 90);
                    path.AddArc(p.Width - d, 0, d, d, 270, 90);
                    path.AddArc(p.Width - d, p.Height - d, d, d, 0, 90);
                    path.AddArc(0, p.Height - d, d, d, 90, 90);
                    path.CloseFigure();
                    p.Region = new Region(path);
                    using (var pen = new Pen(CPanelBorder, 1))
                        e.Graphics.DrawPath(pen, path);
                }
            };
            p.Resize += (s, e) => p.Invalidate();
        }

        private void ShowLoginPanel()
        {
            _loginPanel.Visible = true;
            _addPanel.Visible = false;
            _lblMsg.Text = "";
        }

        private void ShowAddPanel()
        {
            _loginPanel.Visible = false;
            _addPanel.Visible = true;
            _txtAddUser.Text = "";
            _txtAddPass.Text = "";
            _txtAddNote.Text = "";
            _lblAddMsg.Text = "";
            _txtAddUser.Focus();
        }

        private void RefreshAccountList()
        {
            var existing = _accountPanel.Controls.OfType<Panel>().ToList();
            foreach (var p in existing) _accountPanel.Controls.Remove(p);

            var existingButtons = _accountPanel.Controls.OfType<Button>().ToList();
            foreach (var b in existingButtons) _accountPanel.Controls.Remove(b);

            var btnAdd = new Button
            {
                Text = "+ \u6DFB\u52A0\u8D26\u53F7",
                Font = new Font("Microsoft YaHei", 8.5f, FontStyle.Bold),
                ForeColor = CTextDim,
                BackColor = Color.FromArgb(25, 40, 62),
                FlatStyle = FlatStyle.Flat,
                Size = new Size(230, 28),
                Location = new Point(10, 380),
                Cursor = Cursors.Hand
            };
            btnAdd.FlatAppearance.BorderSize = 0;
            btnAdd.Click += BtnAdd_Click;
            _accountPanel.Controls.Add(btnAdd);
            btnAdd.BringToFront();

            int y = 30;
            foreach (var acc in _accounts)
            {
                var item = new Panel
                {
                    Size = new Size(230, 50),
                    Location = new Point(10, y),
                    BackColor = CItemBg,
                    Cursor = Cursors.Hand
                };

                string display = string.IsNullOrEmpty(acc.Note)
                    ? acc.Username
                    : $"{acc.Note} ({acc.Username})";

                var lblName = new Label
                {
                    Text = display,
                    Font = new Font("Microsoft YaHei", 9.5f, FontStyle.Bold),
                    ForeColor = CText,
                    BackColor = Color.Transparent,
                    AutoSize = false,
                    Width = 185,
                    Height = 22,
                    TextAlign = ContentAlignment.MiddleLeft,
                    Location = new Point(10, 3),
                    Cursor = Cursors.Hand,
                    Padding = new Padding(0)
                };
                SetLabelEllipsis(lblName);

                var lblUser = new Label
                {
                    Text = acc.Username,
                    Font = new Font("Microsoft YaHei", 7.5f),
                    ForeColor = CTextDim,
                    BackColor = Color.Transparent,
                    AutoSize = false,
                    Width = 185,
                    Height = 18,
                    TextAlign = ContentAlignment.MiddleLeft,
                    Location = new Point(10, 27),
                    Cursor = Cursors.Hand
                };
                SetLabelEllipsis(lblUser);

                var btnDel = new Button
                {
                    Text = "\u2715",
                    Font = new Font("Consolas", 9f),
                    ForeColor = Color.FromArgb(140, 70, 70),
                    BackColor = Color.Transparent,
                    FlatStyle = FlatStyle.Flat,
                    Size = new Size(26, 26),
                    Location = new Point(200, 2),
                    Cursor = Cursors.Hand
                };
                btnDel.FlatAppearance.BorderSize = 0;
                btnDel.FlatAppearance.MouseOverBackColor = Color.FromArgb(60, 30, 30);
                string userToDelete = acc.Username;
                btnDel.Click += (s, e) => DeleteAccount(userToDelete);

                item.Controls.Add(lblName);
                item.Controls.Add(lblUser);
                item.Controls.Add(btnDel);

                string userToLogin = acc.Username;
                string passToLogin = acc.Password;
                Action clickLogin = () => QuickLogin(userToLogin, passToLogin);

                foreach (Control c in new Control[] { item, lblName, lblUser })
                {
                    Control ctrl = c;
                    ctrl.Click += (s, e) => clickLogin();
                }

                item.MouseEnter += (s, e) => { item.BackColor = CItemHover; };
                item.MouseLeave += (s, e) => { item.BackColor = CItemBg; };
                foreach (Control c in item.Controls)
                {
                    c.MouseEnter += (s, e) => { item.BackColor = CItemHover; };
                    c.MouseLeave += (s, e) => { item.BackColor = CItemBg; };
                }

                _accountPanel.Controls.Add(item);
                item.BringToFront();
                y += 54;
            }

            _accountPanel.AutoScrollMinSize = new Size(0, y + 10);
        }

        private void SetLabelEllipsis(Label lbl)
        {
            lbl.AutoEllipsis = true;
        }

        private void DeleteAccount(string username)
        {
            _accounts.RemoveAll(a => a.Username == username);
            SaveAccounts();
            RefreshAccountList();
        }

        private void QuickLogin(string user, string pass)
        {
            _txtUser.Text = user;
            _txtPass.Text = pass;
            BtnLogin_Click(this, EventArgs.Empty);
        }

        private void BtnAdd_Click(object sender, EventArgs e)
        {
            ShowAddPanel();
        }

        private void BtnAddSave_Click(object sender, EventArgs e)
        {
            string user = _txtAddUser.Text.Trim();
            string pass = _txtAddPass.Text;
            string note = _txtAddNote.Text.Trim();

            if (string.IsNullOrEmpty(user))
            {
                _lblAddMsg.ForeColor = CDanger;
                _lblAddMsg.Text = "\u8BF7\u8F93\u5165\u8D26\u53F7";
                return;
            }
            if (string.IsNullOrEmpty(pass))
            {
                _lblAddMsg.ForeColor = CDanger;
                _lblAddMsg.Text = "\u8BF7\u8F93\u5165\u5BC6\u7801";
                return;
            }

            if (_accounts.Any(a => a.Username == user))
            {
                _lblAddMsg.ForeColor = CGoldDark;
                _lblAddMsg.Text = "\u8BE5\u8D26\u53F7\u5DF2\u5B58\u5728\uFF0C\u5C06\u66F4\u65B0\u5BC6\u7801\u548C\u5907\u6CE8";
                var existing = _accounts.First(a => a.Username == user);
                existing.Password = pass;
                existing.Note = note;
            }
            else
            {
                _accounts.Add(new AccountInfo { Username = user, Password = pass, Note = note });
            }

            SaveAccounts();
            RefreshAccountList();
            _lblAddMsg.ForeColor = Color.FromArgb(90, 200, 120);
            _lblAddMsg.Text = "\u4FDD\u5B58\u6210\u529F";

            var timer = new System.Windows.Forms.Timer { Interval = 1200 };
            timer.Tick += (s, ev) =>
            {
                timer.Stop();
                timer.Dispose();
                ShowLoginPanel();
            };
            timer.Start();
        }

        private void TxtUser_KeyDown(object sender, KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Enter) _txtPass.Focus();
        }

        private void TxtPass_KeyDown(object sender, KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Enter) BtnLogin_Click(sender, e);
        }

        private void BtnLogin_Click(object sender, EventArgs e)
        {
            string user = _txtUser.Text.Trim();
            string pass = _txtPass.Text;

            if (string.IsNullOrEmpty(user))
            {
                _lblMsg.ForeColor = CDanger;
                _lblMsg.Text = "\u8BF7\u8F93\u5165\u8D26\u53F7";
                return;
            }
            if (string.IsNullOrEmpty(pass))
            {
                _lblMsg.ForeColor = CDanger;
                _lblMsg.Text = "\u8BF7\u8F93\u5165\u5BC6\u7801";
                return;
            }

            _btnLogin.Enabled = false;
            _lblMsg.ForeColor = CTextDim;
            _lblMsg.Text = "\u767B\u5F55\u4E2D...";

            string userCopy = user;
            string passCopy = pass;

            var thread = new Thread(() =>
            {
                var result = LoginService.InvokePtlogin(userCopy, passCopy);
                this.BeginInvoke(new Action(() =>
                {
                    if (result.Ok)
                    {
                        Username = userCopy;
                        Password = passCopy;
                        Cookies = result.Cookies;
                        LoginSuccess = true;
                        _lblMsg.ForeColor = Color.FromArgb(90, 200, 120);
                        _lblMsg.Text = "\u767B\u5F55\u6210\u529F\uFF0C\u8FDB\u5165\u6E38\u620F...";
                        this.DialogResult = DialogResult.OK;
                        this.Close();
                    }
                    else
                    {
                        _lblMsg.ForeColor = CDanger;
                        _lblMsg.Text = "\u767B\u5F55\u5931\u8D25: " + (result.Error ?? "\u672A\u77E5\u9519\u8BEF");
                        _btnLogin.Enabled = true;
                    }
                }));
            }) { IsBackground = true };
            thread.Start();
        }
    }
}
