param([string]$User = "40019230082810",
      [string]$Uid = "294150751",
      [string]$Log = "",
      [int]$ExitSec = 7200,
      [int]$Port = 0,
      [switch]$Child)
$ErrorActionPreference = 'Stop'

if ($Port -eq 0) { $Port = Get-Random -Minimum 9100 -Maximum 9999 }
$instanceId = "$PID-$(Get-Random -Minimum 1000 -Maximum 9999)"
$cookieFile = Join-Path $env:TEMP "sjsj_cookies_$Port.json"

function Log($m) { if ($Log) { Add-Content -Path $Log -Value ("[{0:HH:mm:ss}] {1}" -f (Get-Date), $m) } }

function Encrypt-AesForPtlogin {
  param([string]$Plaintext, [string]$Passphrase = 'lzYW5qaXVqa')
  $salt = New-Object byte[] 8
  ([System.Security.Cryptography.RandomNumberGenerator]::Create()).GetBytes($salt)
  $passBytes = [System.Text.Encoding]::UTF8.GetBytes($Passphrase)
  $keyMat = New-Object System.Collections.Generic.List[byte]
  $md5 = [System.Security.Cryptography.MD5]::Create()
  $prev = [byte[]]@()
  while ($keyMat.Count -lt 48) {
    $buf = New-Object byte[] ($prev.Length + $passBytes.Length + $salt.Length)
    if ($prev.Length -gt 0) { [System.Buffer]::BlockCopy($prev, 0, $buf, 0, $prev.Length) }
    [System.Buffer]::BlockCopy($passBytes, 0, $buf, $prev.Length, $passBytes.Length)
    [System.Buffer]::BlockCopy($salt, 0, $buf, $prev.Length + $passBytes.Length, $salt.Length)
    $h = $md5.ComputeHash($buf)
    foreach ($b in $h) { $keyMat.Add($b) }
    $prev = $h
  }
  $aes = [System.Security.Cryptography.Aes]::Create()
  $aes.Mode = [System.Security.Cryptography.CipherMode]::CBC
  $aes.Padding = [System.Security.Cryptography.PaddingMode]::PKCS7
  $aes.Key = $keyMat.GetRange(0, 32).ToArray()
  $aes.IV = $keyMat.GetRange(32, 16).ToArray()
  $ct = $aes.CreateEncryptor().TransformFinalBlock([System.Text.Encoding]::UTF8.GetBytes($Plaintext), 0, $Plaintext.Length)
  $out = New-Object byte[] (16 + $ct.Length)
  [System.Buffer]::BlockCopy([System.Text.Encoding]::ASCII.GetBytes("Salted__"), 0, $out, 0, 8)
  [System.Buffer]::BlockCopy($salt, 0, $out, 8, 8)
  [System.Buffer]::BlockCopy($ct, 0, $out, 16, $ct.Length)
  [Convert]::ToBase64String($out)
}

function Invoke-Ptlogin {
  param([string]$Username, [string]$Password)
  $encPw = Encrypt-AesForPtlogin -Plaintext $Password
  $cj = New-Object System.Net.CookieContainer
  $gReq = [System.Net.HttpWebRequest]::Create('http://ptlogin.4399.com/ptlogin/loginFrame.do?iframeid=stage_login&clientuin=0&clientkey=&pas=0&style=43&app=100&s_url=http%3A%2F%2Fsjsj.4399.com%2F&uin=&aid=100060014&pt_3rd_aid=0&ptredirect=4&havession=0&uinonetype=0&ptlang=2052&low_login_enable=1&partnerid=&pt_3rd_aid=0')
  $gReq.Method = 'GET'; $gReq.CookieContainer = $cj
  $gReq.UserAgent = 'Mozilla/5.0 (Windows NT 10.0; WOW64) AppleWebKit/537.36'
  try { $gR = $gReq.GetResponse(); $gR.Close() } catch { }
  Start-Sleep -Milliseconds 100
  $body = (@(
    "loginFrom=uframe","postLoginHandler=default","layoutSelfAdapting=true","externalLogin=qq",
    "displayMode=popup","layout=vertical","bizId=1202000640","appId=kid_sjsj","gameId=",
    "redirectUrl=$([System.Uri]::EscapeDataString('http://ptlogin.4399.com/ptlogin/checkKidLoginUserCookie.do'))",
    "sessionId=","mainDivId=embed_login_div","includeFcmInfo=false","level=8","regLevel=8","sec=1",
    "password=$([System.Uri]::EscapeDataString($encPw))","iframeId=stage_login",
    "username=$([System.Uri]::EscapeDataString($Username))","autoLogin=on"
  ) -join '&')
  $req = [System.Net.HttpWebRequest]::Create('http://ptlogin.4399.com/ptlogin/login.do?v=1')
  $req.Method = 'POST'; $req.ContentType = 'application/x-www-form-urlencoded'
  $req.CookieContainer = $cj; $req.AllowAutoRedirect = $false
  $req.UserAgent = 'Mozilla/5.0 (Windows NT 10.0; WOW64) AppleWebKit/537.36'
  $req.Referer = 'http://ptlogin.4399.com/ptlogin/loginFrame.do'
  $bx = [System.Text.Encoding]::UTF8.GetBytes($body); $req.ContentLength = $bx.Length
  $s = $req.GetRequestStream(); $s.Write($bx, 0, $bx.Length); $s.Close()
  try {
    $resp = $req.GetResponse()
    $sr = New-Object System.IO.StreamReader($resp.GetResponseStream())
    $html = $sr.ReadToEnd(); $sr.Close(); $resp.Close()
  } catch {
    try { if ($_.Exception.Response) {
      $sr2 = New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())
      $html = $sr2.ReadToEnd(); $sr2.Close()
      $_.Exception.Response.Close()
    } } catch { }
    return @{ ok = $false; error = "login request failed: $($_.Exception.Message)" }
  }
  $cookies = @{}
  foreach ($c in $cj.GetCookies([Uri]'http://ptlogin.4399.com')) { $cookies[$c.Name] = $c.Value }
  foreach ($c in $cj.GetCookies([Uri]'http://4399.com')) { $cookies[$c.Name] = $c.Value }
  foreach ($c in $cj.GetCookies([Uri]'http://sjsj.4399.com')) { $cookies[$c.Name] = $c.Value }
  foreach ($c in $cj.GetCookies([Uri]'http://ptlogin.3304399.net')) { $cookies[$c.Name] = $c.Value }
  Log "ptlogin cookies: $($cookies.Keys -join ', ')"
  if ($cookies.ContainsKey('Pauth') -or $cookies.ContainsKey('Uauth') -or $cookies.ContainsKey('Xauth')) {
    @{ ok = $true; cookies = $cookies }
  } else {
    Log "ptlogin response html (first 200): $($html.Substring(0, [Math]::Min(200, $html.Length)))"
    @{ ok = $false; error = "no auth cookies"; cookies = $cookies }
  }
}

if ($Child) {
  $enc = [System.Text.Encoding]::UTF8
  $loginPage = @"
<!DOCTYPE html><html><head><meta charset="utf-8"><title>SJSJ Login</title>
<style>
html,body{margin:0;padding:0;height:100%;overflow:hidden;background:#0b1c2f;font-family:'Microsoft YaHei',sans-serif;}
.wrap{width:400px;margin:80px auto 0;text-align:center;}
.brand{color:#ffd76a;font-size:28px;font-weight:bold;text-shadow:0 0 12px rgba(255,215,106,.6);letter-spacing:4px;margin-bottom:6px;}
.sub{color:#9db6cd;font-size:13px;letter-spacing:2px;margin-bottom:40px;}
.field{margin:0 auto 16px;width:300px;}
.field input{width:100%;box-sizing:border-box;padding:10px 14px;border:1px solid #2a4a6b;border-radius:4px;background:#0e2240;color:#e0e8f0;font-size:15px;outline:none;}
.field input:focus{border-color:#ffd76a;}
.login-btn{width:300px;padding:12px;background:#ffd76a;color:#0b1c2f;border:none;border-radius:4px;font-size:16px;font-weight:bold;cursor:pointer;margin-top:10px;}
.login-btn:hover{background:#ffe38f;}
.login-btn:disabled{opacity:.5;cursor:not-allowed;}
.msg{color:#ff6b6b;font-size:13px;margin-top:14px;min-height:20px;}
.hint{color:#5a7a9a;font-size:12px;margin-top:30px;}
</style></head><body>
<div class="wrap">
  <div class="brand">Shen Jiang Shi Jie</div>
  <div class="sub">4399 Client</div>
  <div class="field"><input id="u" type="text" placeholder="4399 Account" autofocus></div>
  <div class="field"><input id="p" type="password" placeholder="Password"></div>
  <button class="login-btn" id="btn" onclick="doLogin()">LOGIN</button>
  <div class="msg" id="msg"></div>
  <div class="hint">Auto-enter game after login</div>
</div>
<script>
document.getElementById('p').addEventListener('keydown',function(e){if(e.key==='Enter')doLogin();});
function doLogin(){
  var u=document.getElementById('u').value.trim(),p=document.getElementById('p').value;
  if(!u){document.getElementById('msg').textContent='Enter account';return;}
  if(!p){document.getElementById('msg').textContent='Enter password';return;}
  document.getElementById('btn').disabled=true;
  document.getElementById('msg').textContent='Logging in...';
  document.getElementById('msg').style.color='';
  var xhr=new XMLHttpRequest();
  xhr.open('POST','/api/login',true);
  xhr.setRequestHeader('Content-Type','application/x-www-form-urlencoded');
  xhr.timeout=30000;
  xhr.onreadystatechange=function(){
    if(xhr.readyState===4){
      if(xhr.status===200){
        try{
          var r=JSON.parse(xhr.responseText);
          if(r.ok){
            document.getElementById('msg').style.color='#6bff6b';
            document.getElementById('msg').textContent='Login OK, entering game...';
          } else {
            document.getElementById('msg').textContent='Failed: '+(r.error||'unknown');
            document.getElementById('btn').disabled=false;
          }
        }catch(e){document.getElementById('msg').textContent='Parse error';document.getElementById('btn').disabled=false;}
      } else {
        document.getElementById('msg').textContent='HTTP '+xhr.status;
        document.getElementById('btn').disabled=false;
      }
    }
  };
  xhr.onerror=function(){document.getElementById('msg').textContent='Network error';document.getElementById('btn').disabled=false;};
  xhr.ontimeout=function(){document.getElementById('msg').textContent='Timeout';document.getElementById('btn').disabled=false;};
  xhr.send('username='+encodeURIComponent(u)+'&password='+encodeURIComponent(p));
}
function pollStatus(){
  document.getElementById('msg').textContent='Authenticating...';
  var t=setTimeout(function(){
    var x=new XMLHttpRequest();
    x.open('GET','/api/status',true);
    x.timeout=3000;
    x.onreadystatechange=function(){
      if(x.readyState===4&&x.status===200){
        try{
          var r=JSON.parse(x.responseText);
          if(r.status==='ok'){
            document.getElementById('msg').style.color='#6bff6b';
            document.getElementById('msg').textContent='Login OK, entering game...';
            return;
          } else if(r.status==='error'){
            document.getElementById('msg').textContent='Failed: '+(r.error||'unknown');
            document.getElementById('btn').disabled=false;
            return;
          }
        }catch(e){}
      }
      pollStatus();
    };
    x.onerror=function(){pollStatus();};
    x.ontimeout=function(){pollStatus();};
    x.send();
  },1000);
}
</script></body></html>
"@

  $loginState = @{ status = 'idle'; error = ''; cookies = $null }
  $enc = [System.Text.Encoding]::UTF8

  $l = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Parse('127.0.0.1'), $Port)
  $l.Start()
  Log "child up on $Port (pid=$PID)"

  while ($true) {
    $c = $null
    try { $c = $l.AcceptTcpClient() } catch { break }
    try {
      $st = $c.GetStream(); $st.ReadTimeout = 10000; $st.WriteTimeout = 10000
      $buf = New-Object byte[] 16384
      $totalRead = 0
      $reqStr = ''
      $gotHeaders = $false
      $contentLen = 0
      $deadline = [DateTime]::Now.AddSeconds(8)
      while ([DateTime]::Now -lt $deadline) {
        if ($st.DataAvailable -or $totalRead -eq 0) {
          $n = $st.Read($buf, $totalRead, [Math]::Min(16384 - $totalRead, 4096))
          if ($n -eq 0) { break }
          $totalRead += $n
          $reqStr = $enc.GetString($buf, 0, $totalRead)
          if (-not $gotHeaders -and $reqStr -match "`r`n`r`n") {
            $gotHeaders = $true
            if ($reqStr -match 'Content-Length:\s*(\d+)') { $contentLen = [int]$Matches[1] }
          }
          if ($gotHeaders -and $totalRead -ge ($reqStr.IndexOf("`r`n`r`n") + 4 + $contentLen)) { break }
        }
        Start-Sleep -Milliseconds 50
      }
      if ($totalRead -eq 0) { try { $c.Close() } catch { }; continue }

      $firstLine = ($reqStr -split "`r`n")[0]
      $method = ($firstLine -split ' ')[0]
      $path = ($firstLine -split ' ')[1]

      $bodyData = ""
      if ($reqStr -match "`r`n`r`n(.*)") { $bodyData = $Matches[1] }

      $respBody = $null
      $ct = "text/html; charset=utf-8"

      if ($path -eq '/api/login' -and $method -eq 'POST') {
        $params = @{}
        if ($bodyData -match '^\{') {
          try { $json = $bodyData | ConvertFrom-Json; $params['username'] = $json.username; $params['password'] = $json.password } catch { }
        }
        if ($params.Count -eq 0) {
          foreach ($pair in ($bodyData -split '&')) {
            $kv = $pair -split '=', 2
            if ($kv.Length -eq 2) {
              $params[[System.Uri]::UnescapeDataString($kv[0])] = [System.Uri]::UnescapeDataString($kv[1])
            }
          }
        }
        $loginUser = if ($params.ContainsKey('username')) { $params['username'] } else { '' }
        $loginPass = if ($params.ContainsKey('password')) { $params['password'] } else { '' }
        $loginState.status = 'processing'
        $loginState.error = ''
        $loginState.cookies = $null
        try {
          $r = Invoke-Ptlogin -Username $loginUser -Password $loginPass
          if ($r.ok) {
            $r.cookies | ConvertTo-Json | Set-Content -Path $cookieFile -Encoding UTF8
            $loginState.status = 'ok'
            $loginState.cookies = $r.cookies
            $respBody = '{"ok":true,"status":"ok"}'
          } else {
            $loginState.status = 'error'
            $loginState.error = $r.error
            $respBody = ("{0}" -f ($loginState | ConvertTo-Json -Compress))
          }
        } catch {
          $loginState.status = 'error'
          $loginState.error = $_.Exception.Message
          $respBody = ("{0}" -f ($loginState | ConvertTo-Json -Compress))
        }
        $ct = "application/json; charset=utf-8"
      } elseif ($path -eq '/api/status') {
        $respBody = ("{0}" -f ($loginState | ConvertTo-Json -Compress))
        $ct = "application/json; charset=utf-8"
      } else {
        $respBody = $loginPage
      }

      $respBodyBytes = $enc.GetBytes($respBody)
      $header = "HTTP/1.1 200 OK`r`nContent-Type: $ct`r`nAccess-Control-Allow-Origin: *`r`nConnection: close`r`nContent-Length: $($respBodyBytes.Length)`r`n`r`n"
      $headerBytes = $enc.GetBytes($header)
      $st.Write($headerBytes, 0, $headerBytes.Length)
      $st.Write($respBodyBytes, 0, $respBodyBytes.Length)
      $st.Flush()
    } catch { Log "child req error: $_" }
    try { $c.Close() } catch { }
  }
  exit 0
}

# ==================== PARENT ====================
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$fe = 'HKCU:\Software\Microsoft\Internet Explorer\Main\FeatureControl\FEATURE_BROWSER_EMULATION'
New-Item -Path $fe -Force | Out-Null
Set-ItemProperty -Path $fe -Name 'powershell.exe' -Value 11001 -Type DWord

Add-Type @"
using System;
using System.Runtime.InteropServices;
public class SJMiscD {
  [DllImport("urlmon.dll", CharSet=CharSet.Unicode)] public static extern int UrlMkSetSessionOption(int o, string b, int l, int r);
  [DllImport("wininet.dll", CharSet=CharSet.Unicode)] public static extern bool InternetSetCookie(string url, string name, string value);
}
"@ | Out-Null

$ua = "Mozilla/5.0 (Windows NT 10.0; WOW64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/74.0.3729.169 Safari/537.36"
[void][SJMiscD]::UrlMkSetSessionOption(0x10000001, $ua, $ua.Length * 2, 0)
Log "parent up (pid=$PID, port=$Port); starting child"

$self = "`"" + $PSCommandPath + "`""
$args2 = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $self, '-Port', "$Port", '-Uid', "$Uid", '-User', "$User", '-Child')
if ($Log) { $args2 += @('-Log', $Log) }
$childProc = Start-Process powershell.exe -ArgumentList $args2 -WindowStyle Hidden -PassThru
$childPid = 0
try { if ($childProc) { $childPid = $childProc.Id } } catch {}
Log "child launched (pid=$childPid)"

$ready = $false
for ($i = 0; $i -lt 40; $i++) {
  try {
    $tc = New-Object System.Net.Sockets.TcpClient; $tc.Connect('127.0.0.1', $Port)
    $st = $tc.GetStream()
    $head = [System.Text.Encoding]::ASCII.GetBytes("GET / HTTP/1.1`r`nHost: 127.0.0.1`r`nConnection: close`r`n`r`n")
    $st.Write($head, 0, $head.Length)
    $buf = New-Object byte[] 4096; $n = $st.Read($buf, 0, 4096); $tc.Close()
    $body = [System.Text.Encoding]::UTF8.GetString($buf, 0, [Math]::Max(0, $n))
    if ($body.Contains('Login')) { $ready = $true; break }
  } catch { }
  Start-Sleep -Milliseconds 150
}
Log "port ready=$ready (${i}x150ms)"

$form = New-Object System.Windows.Forms.Form
$form.Text = "SJ - Shen Jiang Shi Jie [Port:$Port]"
$form.StartPosition = 'Manual'
$form.Location = New-Object System.Drawing.Point(0, 0)
$form.ClientSize = New-Object System.Drawing.Size(1024, 640)

$wb = New-Object System.Windows.Forms.WebBrowser
$wb.ScriptErrorsSuppressed = $true
$wb.Size = $form.ClientSize
$wb.Dock = 'Fill'
$form.Controls.Add($wb)

$script:gameUrl = $null
$form.Add_FormClosing({
  try {
    $proc = Get-Process -Id $childPid -ErrorAction SilentlyContinue
    if ($proc) { Stop-Process -Id $childPid -Force -ErrorAction SilentlyContinue }
  } catch {}
})
$wb.Add_NewWindow({ param($s, $e) $e.Cancel = $true })
$wb.Add_DocumentCompleted({
  $url = $wb.Url.ToString()
  Log "doc: $url"
  if ($url -match 'game\.html' -and $url -notmatch '127\.0\.0\.1') {
    Log "game.html detected at top level, wrapping in iframe"
    $gameUrl = $url
    if ($url -match 'uid=(\d+)') {
      $realUid = $Matches[1]
      [void][SJMiscD]::InternetSetCookie("http://sjsj-client.wanwan4399.com/", "shenjiangshijie_uid", $realUid)
      Log "set shenjiangshijie_uid=$realUid from game URL"
    }
    if ($url -match 'username=([^&]+)') {
      $realUser = $Matches[1]
      Log "game username=$realUser"
    }
    $iframeHtml = @"
<!DOCTYPE html><html><head><style>body{margin:0;padding:0;overflow:hidden;background:#000}iframe{width:1024px;height:640px;border:none;position:absolute;top:50%;left:50%;transform:translate(-50%,-50%)}</style></head><body><iframe src="$gameUrl"></iframe></body></html>
"@
    $localGameFile = Join-Path $env:TEMP "sjsj_iframe_$Port.html"
    [System.IO.File]::WriteAllText($localGameFile, $iframeHtml, [System.Text.Encoding]::UTF8)
    $wb.Navigate("file:///$($localGameFile.Replace('\','/'))")
  }
})

[void][SJMiscD]::InternetSetCookie("http://sjsj-client.wanwan4399.com/", "shenjiangshijie_uid", $Uid)
Log "pre-set shenjiangshijie_uid=$Uid"

$form.Add_Shown({ $wb.Navigate("http://127.0.0.1:$Port/") })

if (Test-Path $cookieFile) { Remove-Item $cookieFile -Force -ErrorAction SilentlyContinue }

$pollTimer = New-Object System.Windows.Forms.Timer
$pollTimer.Interval = 500
$pollTimer.Add_Tick({
  if (Test-Path $cookieFile) {
    $pollTimer.Stop()
    Log "cookie file detected"
    try {
      $data = Get-Content $cookieFile -Raw -Encoding UTF8 | ConvertFrom-Json
      $expires = "Thu, 01 Jan 1970 00:00:00 GMT"
      foreach ($name in $data.PSObject.Properties.Name) {
        [void][SJMiscD]::InternetSetCookie("http://.4399.com/", $name, ";expires=$expires")
        [void][SJMiscD]::InternetSetCookie("http://ptlogin.4399.com/", $name, ";expires=$expires")
        [void][SJMiscD]::InternetSetCookie("http://sjsj.4399.com/", $name, ";expires=$expires")
      }
      foreach ($name in $data.PSObject.Properties.Name) {
        $val = $data.$name
        [void][SJMiscD]::InternetSetCookie("http://.4399.com/", $name, $val)
        [void][SJMiscD]::InternetSetCookie("http://ptlogin.4399.com/", $name, $val)
        [void][SJMiscD]::InternetSetCookie("http://sjsj.4399.com/", $name, $val)
        Log "set cookie: $name"
      }
      Remove-Item $cookieFile -Force -ErrorAction SilentlyContinue
      $checkUrl = 'http://ptlogin.4399.com/ptlogin/checkKidLoginUserCookie.do?appId=kid_sjsj&gameUrl=http%3A%2F%2Fsjsj-client.wanwan4399.com%2Fwww_sjsj%2Fgame.html&css=&level=8&loginLevel=8&regLevel=8&onLineStart=false&show=1&isCrossDomain=1&canBack=true&retUrl=http%3A%2F%2Fsjsj-client.wanwan4399.com%2Fwww_sjsj%2Fgame.html'
      Log "navigating to game check URL"
      $wb.Navigate($checkUrl)
    } catch { Log "cookie handler error: $_" }
  }
})
$pollTimer.Start()

$exit = New-Object System.Windows.Forms.Timer
$exit.Interval = $ExitSec * 1000
$exit.Add_Tick({ $form.Close() })
$exit.Start()

Log "form ready, run"
[System.Windows.Forms.Application]::Run($form)
Log "=== exit ==="
