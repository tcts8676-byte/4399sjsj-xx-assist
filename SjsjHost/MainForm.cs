using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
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
            this.ClientSize = new Size(1040, 630);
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
                Width = this.ClientSize.Width - 130,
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
            int gameHeight = this.ClientSize.Height - gameTop;

            _webBrowser = new WebBrowser
            {
                ScriptErrorsSuppressed = true,
                Dock = DockStyle.None,
                Size = new Size(this.ClientSize.Width, gameHeight),
                Location = new Point(0, gameTop),
                ScrollBarsEnabled = false,
                IsWebBrowserContextMenuEnabled = false,
                Margin = new Padding(0),
                BackColor = Color.Black
            };
            _webBrowser.DocumentCompleted += WebBrowser_DocumentCompleted;
            this.Controls.Add(_webBrowser);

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
                var rgn = CreateRectRgn(2, 2, this.ClientSize.Width - 4, this.ClientSize.Height - 34);
                SetWindowRgn(hWnd, rgn, true);
            }
            catch { }
        }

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

        private void MainForm_FormClosing(object sender, FormClosingEventArgs e)
        {
            try { FlashHelper.CleanupRegistration(); } catch { }
        }

        private void Log(string msg)
        {
            try { File.AppendAllText(_logFile, $"[{DateTime.Now:HH:mm:ss}] {msg}\r\n"); } catch { }
        }
    }
}
