param(
    [string]$FlexSdk = "$env:USERPROFILE\SDKs\flex416",
    [string]$PlayerGlobal = "$env:USERPROFILE\SDKs\playerglobal32_0.swc",
    [string]$Java = "D:\path\jre8\bin\java.exe",
    [string]$Output = "$PSScriptRoot\dist\hook.swf"
)

$ErrorActionPreference = 'Stop'
$Compiler = Join-Path $FlexSdk 'lib\mxmlc.jar'
foreach ($File in @($Compiler, $PlayerGlobal, $Java)) {
    if (!(Test-Path -LiteralPath $File)) { throw "Build dependency missing: $File" }
}
if (!(Test-Path -LiteralPath (Split-Path -Parent $Output))) {
    throw "Output parent directory missing: $Output"
}

# F12 build time injection.
# This file is intentionally ASCII-only: PowerShell 5.1 parses BOM-less scripts
# with the ANSI code page, and non-ASCII comment bytes near a line break can
# swallow it (previously a full-width ")" merged the following Get-Date line
# into the comment, so $buildTime silently stayed empty and F12 showed "").
# Idempotent: supports both the __BUILD_TIME__ placeholder and an already baked
# BUILD_TIME:String = "..." constant.
$buildTime = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
$sourceFile = Join-Path $PSScriptRoot 'farm\HudPanel.as'
$content = Get-Content -LiteralPath $sourceFile -Raw -Encoding UTF8
$content = $content.Replace("__BUILD_TIME__", $buildTime)
$content = $content -replace 'BUILD_TIME:String = "[^"]*"', ('BUILD_TIME:String = "' + $buildTime + '"')
Set-Content -LiteralPath $sourceFile -Value $content -Encoding UTF8 -NoNewline

& $Java "-Dflexlib=$FlexSdk\frameworks" -jar $Compiler `
    '-load-config=' "-source-path+=$PSScriptRoot" "-source-path+=$(Join-Path $PSScriptRoot '..\util')" "-output=$Output" `
    '-swf-version=11' "-external-library-path+=$PlayerGlobal" `
    '-debug=false' '-optimize=true' '-includes+=mythkF5' '-includes+=mythkF9' '-includes+=JChainFilter' '-includes+=AttackRate' "$PSScriptRoot\Hook.as"
if ($LASTEXITCODE -ne 0) { throw "Hook build failed: $LASTEXITCODE" }
"Built: $Output"
"Build time: $buildTime"
