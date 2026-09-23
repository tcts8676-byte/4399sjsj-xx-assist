using System;
using System.Collections.Generic;
using System.Net;
using System.Text;
using System.Threading;

namespace SjsjHost
{
    public class PtloginResult
    {
        public bool Ok { get; set; }
        public string Error { get; set; }
        public Dictionary<string, string> Cookies { get; set; } = new Dictionary<string, string>();
    }

    public static class LoginService
    {
        private const string Ua = "Mozilla/5.0 (Windows NT 10.0; WOW64) AppleWebKit/537.36";

        public static PtloginResult InvokePtlogin(string username, string password)
        {
            string encPw = CryptoHelper.EncryptAesForPtlogin(password);
            var cj = new CookieContainer();

            // GET loginFrame.do to initialize cookies
            try
            {
                var gReq = (HttpWebRequest)WebRequest.Create(
                    "http://ptlogin.4399.com/ptlogin/loginFrame.do?iframeid=stage_login&clientuin=0&clientkey=&pas=0&style=43&app=100&s_url=http%3A%2F%2Fsjsj.4399.com%2F&uin=&aid=100060014&pt_3rd_aid=0&ptredirect=4&havession=0&uinonetype=0&ptlang=2052&low_login_enable=1&partnerid=&pt_3rd_aid=0");
                gReq.Method = "GET";
                gReq.CookieContainer = cj;
                gReq.UserAgent = Ua;
                try { var r = gReq.GetResponse(); r.Close(); } catch { }
            }
            catch { }

            Thread.Sleep(100);

            // POST login.do
            string redirectUrl = Uri.EscapeDataString("http://ptlogin.4399.com/ptlogin/checkKidLoginUserCookie.do");
            var pairs = new List<string>
            {
                "loginFrom=uframe",
                "postLoginHandler=default",
                "layoutSelfAdapting=true",
                "externalLogin=qq",
                "displayMode=popup",
                "layout=vertical",
                "bizId=1202000640",
                "appId=kid_sjsj",
                "gameId=",
                $"redirectUrl={redirectUrl}",
                "sessionId=",
                "mainDivId=embed_login_div",
                "includeFcmInfo=false",
                "level=8",
                "regLevel=8",
                "sec=1",
                $"password={Uri.EscapeDataString(encPw)}",
                "iframeId=stage_login",
                $"username={Uri.EscapeDataString(username)}",
                "autoLogin=on"
            };
            string body = string.Join("&", pairs);

            string html = "";
            var result = new PtloginResult();

            try
            {
                var req = (HttpWebRequest)WebRequest.Create("http://ptlogin.4399.com/ptlogin/login.do?v=1");
                req.Method = "POST";
                req.ContentType = "application/x-www-form-urlencoded";
                req.CookieContainer = cj;
                req.AllowAutoRedirect = false;
                req.UserAgent = Ua;
                req.Referer = "http://ptlogin.4399.com/ptlogin/loginFrame.do";

                byte[] bodyBytes = Encoding.UTF8.GetBytes(body);
                req.ContentLength = bodyBytes.Length;
                using (var s = req.GetRequestStream())
                    s.Write(bodyBytes, 0, bodyBytes.Length);

                try
                {
                    var resp = req.GetResponse();
                    using (var sr = new System.IO.StreamReader(resp.GetResponseStream()))
                        html = sr.ReadToEnd();
                    resp.Close();
                }
                catch (WebException wex) when (wex.Response != null)
                {
                    using (var sr = new System.IO.StreamReader(wex.Response.GetResponseStream()))
                        html = sr.ReadToEnd();
                    wex.Response.Close();
                }
                catch (Exception ex)
                {
                    result.Ok = false;
                    result.Error = "login request failed: " + ex.Message;
                    return result;
                }

                // Collect cookies from multiple domains
                string[] domains = {
                    "http://ptlogin.4399.com",
                    "http://4399.com",
                    "http://sjsj.4399.com",
                    "http://ptlogin.3304399.net"
                };
                foreach (var d in domains)
                {
                    foreach (Cookie c in cj.GetCookies(new Uri(d)))
                        result.Cookies[c.Name] = c.Value;
                }

                if (result.Cookies.ContainsKey("Pauth") || result.Cookies.ContainsKey("Uauth") || result.Cookies.ContainsKey("Xauth"))
                {
                    result.Ok = true;
                }
                else
                {
                    result.Ok = false;
                    result.Error = "no auth cookies";
                }
            }
            catch (Exception ex)
            {
                result.Ok = false;
                result.Error = ex.Message;
            }

            return result;
        }
    }
}
