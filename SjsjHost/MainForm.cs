using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;

namespace SjsjHost
{
    public class MainForm : Form
    {
        [DllImport("urlmon.dll", CharSet = CharSet.Unicode)]
        private static extern int UrlMkSetSessionOption(int option, string buffer, int bufferLength, int reserved);

        [DllImport("wininet.dll", CharSet = CharSet.Unicode)]
        private static extern bool InternetSetCookie(string url, string name, string value);

        [DllImport("user32.dll")]
        private static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);

        [DllImport("user32.dll")]
        private static extern int GetWindowLong(IntPtr hWnd, int nIndex);

        [DllImport("user32.dll")]
        private static extern IntPtr FindWindowEx(IntPtr hwndParent, IntPtr hwndChildAfter, string lpszClass, string lpszWindow);

        [DllImport("user32.dll")]
        private static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);

        [DllImport("user32.dll")]
        private static extern bool MoveWindow(IntPtr hWnd, int X, int Y, int nWidth, int nHeight, bool bRepaint);

        [DllImport("user32.dll")]
        private static extern bool SetWindowRgn(IntPtr hWnd, IntPtr hRgn, bool bRedraw);

        [DllImport("gdi32.dll")]
        private static extern IntPtr CreateRectRgn(int nLeftRect, int nTopRect, int nRightRect, int nBottomRect);

        [DllImport("user32.dll")]
        private static extern bool ReleaseCapture();

        [DllImport("user32.dll")]
        private static extern int SendMessage(IntPtr hWnd, int Msg, int wParam, int lParam);

        private const int GWL_STYLE = -16;
        private const int GWL_EXSTYLE = -20;
        private const int WS_VSCROLL = 0x00200000;
        private const int WS_HSCROLL = 0x00100000;
        private const int WS_BORDER = 0x00800000;
        private const int WS_EX_CLIENTEDGE = 0x00000200;
        private const int WS_EX_DLGMODALFRAME = 0x00000001;
        private const int WS_EX_STATICEDGE = 0x00020000;
        private const uint SWP_FRAMECHANGED = 0x0020;
        private const uint SWP_NOZORDER = 0x0004;
        private const uint SWP_NOOWNERZORDER = 0x0200;
        private const int URLMON_OPTION_USERAGENT = 0x10000001;
        private const int WM_NCLBUTTONDOWN = 0xA1;
        private const int HTCAPTION = 0x2;
        private static readonly string Expires = "Thu, 01 Jan 1970 00:00:00 GMT";

        private readonly string _username;
        private readonly string _uid;
        private readonly Dictionary<string, string> _cookies;
        private readonly string _logFile;

        private WebBrowser _webBrowser;
        private Panel _sidebarPanel;
        private Label _statusLabel;
        private Label _taskLabel;
        private TextBox _logBox;

        private bool _gameLoaded;

        public MainForm(string username, string uid, Dictionary<string, string> cookies)
        {
            _username = username;
            _uid = uid;
            _cookies = cookies;
            _logFile = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, $"game_log_{uid}.txt");

            InitializeComponent();
            SetUserAgent();

            this.Shown += MainForm_Shown;
        }

        private void SetUserAgent()
        {
            string ua = "Mozilla/5.0 (Windows NT 10.0; WOW64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/74.0.3729.169 Safari/537.36";
            UrlMkSetSessionOption(URLMON_OPTION_USERAGENT, ua, ua.Length * 2, 0);
        }

        private void InitializeComponent()
        {
            this.Text = "\u9EA6\u82BD\u7CD6 [" + _username + "]";
            this.StartPosition = FormStartPosition.Manual;
            this.Location = new Point(0, 0);
            this.ClientSize = new Size(1170, 590);
            this.FormBorderStyle = FormBorderStyle.None;
            this.MaximizeBox = false;
            this.BackColor = Color.FromArgb(0, 0, 0);
            this.Padding = new Padding(0);

            try
            {
                var icon = FlashHelper.LoadIconFromResource();
                if (icon != null) this.Icon = icon;
            }
            catch { }

            var titleBar = new Panel
            {
                Height = 30,
                Dock = DockStyle.Top,
                BackColor = Color.FromArgb(26, 26, 46)
            };
            titleBar.MouseDown += TitleBar_MouseDown;
            this.Controls.Add(titleBar);

            var titleText = new Label
            {
                Text = "\u9EA6\u82BD\u7CD6 [" + _username + "]",
                ForeColor = Color.White,
                Font = new Font("Microsoft YaHei", 9f),
                AutoSize = false,
                Width = 1000,
                Height = 30,
                Location = new Point(10, 0),
                TextAlign = ContentAlignment.MiddleLeft
            };
            titleText.MouseDown += TitleBar_MouseDown;
            titleBar.Controls.Add(titleText);

            var btnClose = new Button
            {
                Text = "\u2715",
                FlatStyle = FlatStyle.Flat,
                ForeColor = Color.White,
                BackColor = Color.FromArgb(90, 26, 26),
                Size = new Size(40, 30),
                Dock = DockStyle.Right,
                Font = new Font("Microsoft YaHei", 10f),
                Cursor = Cursors.Hand
            };
            btnClose.FlatAppearance.BorderSize = 0;
            btnClose.Click += (s, e) => this.Close();
            titleBar.Controls.Add(btnClose);

            var btnMin = new Button
            {
                Text = "\u2014",
                FlatStyle = FlatStyle.Flat,
                ForeColor = Color.White,
                BackColor = Color.FromArgb(40, 40, 60),
                Size = new Size(40, 30),
                Dock = DockStyle.Right,
                Font = new Font("Microsoft YaHei", 10f),
                Cursor = Cursors.Hand
            };
            btnMin.FlatAppearance.BorderSize = 0;
            btnMin.Click += (s, e) => this.WindowState = FormWindowState.Minimized;
            titleBar.Controls.Add(btnMin);

            int gameTop = 30;
            int gameHeight = 560;

            _webBrowser = new WebBrowser
            {
                ScriptErrorsSuppressed = true,
                Dock = DockStyle.None,
                Size = new Size(1180, gameHeight + 10),
                Location = new Point(-5, gameTop - 5),
                ScrollBarsEnabled = false,
                IsWebBrowserContextMenuEnabled = false,
                Margin = new Padding(0),
                BackColor = Color.Black
            };
            _webBrowser.DocumentCompleted += WebBrowser_DocumentCompleted;
            this.Controls.Add(_webBrowser);

            CreateSidebar(gameTop, gameHeight);
            _sidebarPanel.BringToFront();

            this.Controls.Add(titleBar);
            titleBar.BringToFront();

            this.FormClosing += MainForm_FormClosing;
            this.Load += MainForm_Load;
        }

        private void TitleBar_MouseDown(object sender, MouseEventArgs e)
        {
            if (e.Button == MouseButtons.Left)
            {
                ReleaseCapture();
                SendMessage(Handle, WM_NCLBUTTONDOWN, HTCAPTION, 0);
            }
        }

        private void MainForm_Load(object sender, EventArgs e)
        {
            StartBorderStripping();
        }

        private void StartBorderStripping()
        {
            StripScrollBars();
            int count = 0;
            var timer = new System.Windows.Forms.Timer { Interval = 100 };
            timer.Tick += (s, ev) =>
            {
                count++;
                StripScrollBars();
                if (count >= 50)
                {
                    var t = (System.Windows.Forms.Timer)s;
                    t.Stop();
                    t.Dispose();
                }
            };
            timer.Start();
        }

        private void StripScrollBars()
        {
            try
            {
                if (_webBrowser.Handle == IntPtr.Zero) return;
                StripWindowBorders(_webBrowser.Handle);
                StripChildWindows(_webBrowser.Handle);
            }
            catch { }
        }

        private void StripChildWindows(IntPtr parent)
        {
            IntPtr child = IntPtr.Zero;
            while (true)
            {
                child = FindWindowEx(parent, child, null, null);
                if (child == IntPtr.Zero) break;
                StripWindowBorders(child);
                ExpandChildWindow(child);
                StripChildWindows(child);
            }
        }

        private void StripWindowBorders(IntPtr hWnd)
        {
            int style = GetWindowLong(hWnd, GWL_STYLE);
            style &= ~(WS_VSCROLL | WS_HSCROLL | WS_BORDER);
            SetWindowLong(hWnd, GWL_STYLE, style);

            int exStyle = GetWindowLong(hWnd, GWL_EXSTYLE);
            exStyle &= ~(WS_EX_CLIENTEDGE | WS_EX_DLGMODALFRAME | WS_EX_STATICEDGE);
            SetWindowLong(hWnd, GWL_EXSTYLE, exStyle);

            SetWindowPos(hWnd, IntPtr.Zero, 0, 0, 0, 0,
                SWP_FRAMECHANGED | SWP_NOZORDER | SWP_NOOWNERZORDER | 0x0001 | 0x0002);
        }

        private void ExpandChildWindow(IntPtr hWnd)
        {
            try
            {
                var rgn = CreateRectRgn(2, 2, 1170, 558);
                SetWindowRgn(hWnd, rgn, true);
            }
            catch { }
        }

        private void CreateSidebar(int gameTop, int gameHeight)
        {
            _sidebarPanel = new Panel
            {
                Size = new Size(150, gameHeight),
                Location = new Point(1020, gameTop),
                BackColor = Color.FromArgb(26, 26, 46)
            };
            this.Controls.Add(_sidebarPanel);

            var titleLabel = new Label
            {
                Text = "\u81EA\u52A8\u6302\u673A",
                Font = new Font("Microsoft YaHei", 11f, FontStyle.Bold),
                ForeColor = Color.FromArgb(255, 215, 106),
                BackColor = Color.Transparent,
                AutoSize = false,
                Width = 150,
                Height = 30,
                TextAlign = ContentAlignment.MiddleCenter,
                Location = new Point(0, 8)
            };
            _sidebarPanel.Controls.Add(titleLabel);

            var sep = new Panel { Height = 1, BackColor = Color.FromArgb(51, 51, 51), Width = 130, Location = new Point(10, 40) };
            _sidebarPanel.Controls.Add(sep);

            int y = 50;
            AddSidebarButton("\u622A\u56FE", y, Color.FromArgb(42, 74, 107), OnScreenshotClick);
            y += 34;
            AddSidebarButton("\u53D6\u5750\u6807", y, Color.FromArgb(42, 74, 107), OnGetCoordsClick);
            y += 40;

            AddSidebarButton("\u81EA\u52A8\u65E5\u5E38", y, Color.FromArgb(14, 90, 58), OnAutoDailyClick);
            y += 34;
            AddSidebarButton("\u5929\u547D\u517D", y, Color.FromArgb(14, 90, 58), OnDestinyBeastClick);
            y += 34;
            AddSidebarButton("\u6218\u9B42\u6BBF", y, Color.FromArgb(14, 90, 58), OnWarSoulClick);
            y += 34;
            AddSidebarButton("\u8FDC\u822A", y, Color.FromArgb(14, 90, 58), OnVoyageClick);
            y += 40;

            AddSidebarButton("\u505C\u6B62", y, Color.FromArgb(90, 26, 26), OnStopClick);
            y += 44;

            _statusLabel = new Label
            {
                Text = "\u5C31\u7EEA",
                Font = new Font("Consolas", 8f),
                ForeColor = Color.FromArgb(83, 215, 105),
                BackColor = Color.FromArgb(15, 52, 96),
                AutoSize = false,
                Width = 150,
                Height = 20,
                Location = new Point(0, y),
                Padding = new Padding(4, 0, 0, 0),
                TextAlign = ContentAlignment.MiddleLeft
            };
            _sidebarPanel.Controls.Add(_statusLabel);
            y += 20;

            _taskLabel = new Label
            {
                Text = "\u6682\u65E0\u6267\u884C",
                Font = new Font("Consolas", 7f),
                ForeColor = Color.FromArgb(170, 221, 255),
                BackColor = Color.FromArgb(15, 52, 96),
                AutoSize = false,
                Width = 150,
                Height = 18,
                Location = new Point(0, y),
                Padding = new Padding(4, 0, 0, 0),
                TextAlign = ContentAlignment.MiddleLeft
            };
            _sidebarPanel.Controls.Add(_taskLabel);
            y += 22;

            _logBox = new TextBox
            {
                Multiline = true,
                ReadOnly = true,
                BackColor = Color.FromArgb(10, 10, 26),
                ForeColor = Color.FromArgb(0, 255, 136),
                Font = new Font("Consolas", 7f),
                BorderStyle = BorderStyle.None,
                ScrollBars = ScrollBars.Vertical,
                Location = new Point(10, y),
                Width = 130,
                Height = _sidebarPanel.Height - y - 8
            };
            _sidebarPanel.Controls.Add(_logBox);
        }

        private void AddSidebarButton(string text, int y, Color backColor, EventHandler onClick)
        {
            var btn = new Button
            {
                Text = text,
                Font = new Font("Microsoft YaHei", 9f, FontStyle.Bold),
                ForeColor = Color.FromArgb(224, 224, 224),
                BackColor = backColor,
                FlatStyle = FlatStyle.Flat,
                Size = new Size(130, 28),
                Location = new Point(10, y),
                Cursor = Cursors.Hand
            };
            btn.FlatAppearance.BorderSize = 0;
            btn.Click += onClick;
            _sidebarPanel.Controls.Add(btn);
        }

        private void OnAutoDailyClick(object sender, EventArgs e) { RunScript("auto_daily.yaml"); }
        private void OnDestinyBeastClick(object sender, EventArgs e) { RunScript("auto_destiny_beast.yaml"); }
        private void OnWarSoulClick(object sender, EventArgs e) { RunScript("auto_war_soul.yaml"); }
        private void OnVoyageClick(object sender, EventArgs e) { RunScript("auto_voyage.yaml"); }

        // ── Cookie injection + game load (mirrors PS1 parent flow) ──

        private void MainForm_Shown(object sender, EventArgs e)
        {
            // First navigate to about:blank to initialize the WebBrowser's cookie jar
            // (PS1 flow: browser loads login page from 127.0.0.1 first, so cookie jar is ready)
            _webBrowser.Navigate("about:blank");
            _webBrowser.DocumentCompleted += OnBlankPageLoaded;
        }

        private void OnBlankPageLoaded(object sender, WebBrowserDocumentCompletedEventArgs e)
        {
            _webBrowser.DocumentCompleted -= OnBlankPageLoaded;

            InjectBodyReset();
            InjectAllCookies();

            var timer = new System.Windows.Forms.Timer { Interval = 1000 };
            timer.Tick += OnDelayTimerTick;
            timer.Start();
        }

        private void OnDelayTimerTick(object sender, EventArgs e)
        {
            var timer = (System.Windows.Forms.Timer)sender;
            timer.Stop();
            timer.Dispose();
            NavigateToCheck();
        }

        private void InjectAllCookies()
        {
            Log($"injecting cookies for {_username} (uid={_uid})");

            string[] cookieDomains = {
                "http://.4399.com/",
                "http://ptlogin.4399.com/",
                "http://sjsj.4399.com/"
            };

            // Step 1: clear old cookies (same as PS1)
            foreach (var kv in _cookies)
            {
                foreach (var d in cookieDomains)
                    InternetSetCookie(d, kv.Key, ";expires=" + Expires);
            }

            // Step 2: pre-set shenjiangshijie_uid BEFORE other cookies (same as PS1)
            string[] gameDomains = {
                "http://sjsj-client.wanwan4399.com/",
                "http://.4399.com/",
                "http://ptlogin.4399.com/",
                "http://sjsj.4399.com/"
            };
            foreach (var d in gameDomains)
                InternetSetCookie(d, "shenjiangshijie_uid", _uid);
            Log($"pre-set shenjiangshijie_uid={_uid}");

            // Step 3: inject all ptlogin auth cookies
            foreach (var kv in _cookies)
            {
                foreach (var d in cookieDomains)
                    InternetSetCookie(d, kv.Key, kv.Value);
                Log($"cookie: {kv.Key}");
            }
        }

        private void NavigateToCheck()
        {
            string checkUrl = "http://ptlogin.4399.com/ptlogin/checkKidLoginUserCookie.do"
                + "?appId=kid_sjsj"
                + "&gameUrl=http%3A%2F%2Fsjsj-client.wanwan4399.com%2Fwww_sjsj%2Fgame.html"
                + "&css=&level=8&loginLevel=8&regLevel=8"
                + "&onLineStart=false&show=1&isCrossDomain=1&canBack=true"
                + "&retUrl=http%3A%2F%2Fsjsj-client.wanwan4399.com%2Fwww_sjsj%2Fgame.html";

            Log("navigating to check URL");
            _webBrowser.Navigate(checkUrl);
        }

        // ── Browser events ──

        private void WebBrowser_DocumentCompleted(object sender, WebBrowserDocumentCompletedEventArgs e)
        {
            string url = _webBrowser.Url?.ToString() ?? "";
            Log($"doc: {url}");

            StripScrollBars();
            InjectBodyReset();
            InjectIframeReset();
            StartBorderStripping();

            if (url.Contains("game.html") && !_gameLoaded)
            {
                _gameLoaded = true;
                Log("game.html detected, wrapping in iframe");

                string realUid = ExtractParam(url, "uid");
                string realUser = ExtractParam(url, "username");

                if (!string.IsNullOrEmpty(realUid))
                {
                    InternetSetCookie("http://sjsj-client.wanwan4399.com/", "shenjiangshijie_uid", realUid);
                    Log($"set shenjiangshijie_uid={realUid} from game URL");
                }
                if (!string.IsNullOrEmpty(realUser))
                    Log($"game username={realUser}");

                string safeUrl = url.Replace("&", "&amp;");
                string iframeHtml = @"<!DOCTYPE html><html><head><meta http-equiv=""X-UA-Compatible"" content=""IE=edge""><style>" +
                    @"*{margin:0!important;padding:0!important;border:0!important}html,body{width:100%!important;height:100%!important;overflow:hidden!important;background:#000!important}" +
                    @"</style></head><body><iframe id=""gf"" src=""" + safeUrl + @""" scrolling=""no"" allowfullscreen=""true"" " +
                    @"style=""position:fixed!important;top:0!important;left:0!important;width:100%!important;height:100%!important;border:0!important;margin:0!important;padding:0!important""></iframe></body></html>";
                string localFile = Path.Combine(Path.GetTempPath(), $"sjsj_iframe_{_uid}.html");
                File.WriteAllText(localFile, iframeHtml, Encoding.UTF8);
                _webBrowser.Navigate("file:///" + localFile.Replace("\\", "/"));
            }
        }

        private void InjectBodyReset()
        {
            try
            {
                if (_webBrowser.Document?.Body != null)
                    _webBrowser.Document.Body.Style = "margin:0;padding:0;overflow:hidden;background:#000";
                if (_webBrowser.Document?.GetElementsByTagName("html").Count > 0)
                    _webBrowser.Document.GetElementsByTagName("html")[0].Style = "margin:0;padding:0;overflow:hidden;background:#000";
                if (_webBrowser.Handle != IntPtr.Zero)
                {
                    int style = GetWindowLong(_webBrowser.Handle, GWL_STYLE);
                    style &= ~(WS_VSCROLL | WS_HSCROLL);
                    SetWindowLong(_webBrowser.Handle, GWL_STYLE, style);
                }
            }
            catch { }
        }

        private void InjectIframeReset()
        {
            try
            {
                if (_webBrowser.Document == null) return;
                var iframes = _webBrowser.Document.GetElementsByTagName("iframe");
                foreach (HtmlElement iframe in iframes)
                {
                    iframe.Style = "position:fixed;top:0;left:0;width:100%;height:100%;border:0;margin:0;padding:0;overflow:hidden";
                }
                var doc = _webBrowser.Document;
                if (doc.Body != null)
                    doc.Body.Style = "margin:0;padding:0;overflow:hidden;background:#000;width:100%;height:100%";
                if (doc.GetElementsByTagName("html").Count > 0)
                    doc.GetElementsByTagName("html")[0].Style = "margin:0;padding:0;overflow:hidden;background:#000;width:100%;height:100%";
                if (doc.GetElementsByTagName("style").Count > 0)
                {
                    var styleEl = doc.GetElementsByTagName("style")[0];
                    styleEl.InnerHtml = "*{margin:0!important;padding:0!important;border:0!important;box-sizing:border-box!important}html,body{width:100%!important;height:100%!important;overflow:hidden!important;background:#000!important}";
                }
            }
            catch { }
        }

        private string ExtractParam(string url, string name)
        {
            var m = Regex.Match(url, $@"{name}=([^&]+)");
            return m.Success ? Uri.UnescapeDataString(m.Groups[1].Value) : null;
        }

        // ── Sidebar callbacks ──

        private void OnScreenshotClick(object sender, EventArgs e)
        {
            try
            {
                string dir = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "screenshots");
                Directory.CreateDirectory(dir);
                string path = Path.Combine(dir, $"shot_{DateTime.Now:yyyyMMdd_HHmmss}.png");
                var screenPos = this.PointToScreen(_webBrowser.Location);
                using (var bmp = new Bitmap(_webBrowser.Width, _webBrowser.Height))
                {
                    using (var g = Graphics.FromImage(bmp))
                        g.CopyFromScreen(screenPos, Point.Empty, _webBrowser.Size);
                    bmp.Save(path, System.Drawing.Imaging.ImageFormat.Png);
                }
                AppendLog($"\u622A\u56FE: {Path.GetFileName(path)}");
            }
            catch (Exception ex) { AppendLog($"\u622A\u56FE\u5931\u8D25: {ex.Message}"); }
        }

        private void OnGetCoordsClick(object sender, EventArgs e)
        {
            try
            {
                var screenPos = this.PointToScreen(_webBrowser.Location);
                var mousePos = Cursor.Position;
                int x = mousePos.X - screenPos.X;
                int y = mousePos.Y - screenPos.Y;
                AppendLog($"\u5750\u6807: x={x}, y={y}");
            }
            catch (Exception ex) { AppendLog($"\u53D6\u5750\u6807\u5931\u8D25: {ex.Message}"); }
        }

        // ── Script runner ──

        private Thread _scriptThread;
        private volatile bool _scriptRunning;

        private void RunScript(string filename)
        {
            if (_scriptRunning)
            {
                AppendLog("\u505C\u6B62\u5F53\u524D\u4EFB\u52A1...");
                _scriptRunning = false;
                _scriptThread?.Join(5000);
            }

            string scriptPath = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "scripts", filename);
            if (!File.Exists(scriptPath))
            {
                AppendLog($"\u811A\u672C\u4E0D\u5B58\u5728: {filename}");
                return;
            }

            string label = filename.Replace("auto_", "").Replace(".yaml", "");
            SetStatus("\u6267\u884C\u4E2D");
            SetTask(label);
            AppendLog($"\u5F00\u59CB: {label}");

            _scriptRunning = true;
            _scriptThread = new Thread(() =>
            {
                try
                {
                    string autoTestDir = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "..", "auto_test");
                    var psi = new ProcessStartInfo
                    {
                        FileName = "python",
                        Arguments = $"\"{Path.Combine(autoTestDir, "run_script.py")}\" \"{scriptPath}\" \"{Path.Combine(autoTestDir, "config.yaml")}\"",
                        UseShellExecute = false,
                        CreateNoWindow = true,
                        RedirectStandardOutput = true,
                        RedirectStandardError = true,
                        WorkingDirectory = autoTestDir
                    };
                    var proc = Process.Start(psi);
                    proc.OutputDataReceived += (s, ev) => { if (ev.Data != null) AppendLog(ev.Data); };
                    proc.ErrorDataReceived += (s, ev) => { if (ev.Data != null) AppendLog(ev.Data); };
                    proc.BeginOutputReadLine();
                    proc.BeginErrorReadLine();
                    proc.WaitForExit(300000);
                    AppendLog(_scriptRunning ? $"\u5B8C\u6210: {label}" : $"\u5DF2\u505C\u6B62: {label}");
                    SetStatus(_scriptRunning ? "\u5B8C\u6210" : "\u5DF2\u505C\u6B62");
                }
                catch (Exception ex) { AppendLog($"\u51FA\u9519: {ex.Message}"); SetStatus("\u51FA\u9519"); }
                finally { SetTask("\u6682\u65E0\u6267\u884C"); _scriptRunning = false; }
            }) { IsBackground = true };
            _scriptThread.Start();
        }

        private void OnStopClick(object sender, EventArgs e)
        {
            _scriptRunning = false;
            AppendLog("\u5DF2\u505C\u6B62");
            SetStatus("\u5DF2\u505C\u6B62");
            SetTask("\u6682\u65E0\u6267\u884C");
        }

        // ── Helpers ──

        private void AppendLog(string msg)
        {
            if (this.InvokeRequired) { this.BeginInvoke(new Action(() => AppendLog(msg))); return; }
            _logBox.AppendText($"[{DateTime.Now:HH:mm:ss}] {msg}\r\n");
        }

        private void SetStatus(string text)
        {
            if (this.InvokeRequired) { this.BeginInvoke(new Action(() => SetStatus(text))); return; }
            _statusLabel.Text = text;
        }

        private void SetTask(string text)
        {
            if (this.InvokeRequired) { this.BeginInvoke(new Action(() => SetTask(text))); return; }
            _taskLabel.Text = text;
        }

        private void MainForm_FormClosing(object sender, FormClosingEventArgs e)
        {
            try { _scriptRunning = false; FlashHelper.CleanupRegistration(); } catch { }
        }

        private void Log(string msg)
        {
            try { File.AppendAllText(_logFile, $"[{DateTime.Now:HH:mm:ss}] {msg}\r\n"); } catch { }
        }
    }
}
