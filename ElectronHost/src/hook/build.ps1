param(
    [string]$FlexSdk = "$env:USERPROFILE\SDKs\flex416",
    [string]$PlayerGlobal = "$env:USERPROFILE\SDKs\playerglobal32_0.swc",
    [string]$Java = "$env:USERPROFILE\SDKs\jre8\jdk8u504-b01-jre\bin\java.exe",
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

& $Java "-Dflexlib=$FlexSdk\frameworks" -jar $Compiler `
    '-load-config=' "-source-path+=$PSScriptRoot" "-output=$Output" `
    '-swf-version=11' "-external-library-path+=$PlayerGlobal" `
    '-debug=false' '-optimize=true' '-includes+=mythkF5' '-includes+=mythkF9' "$PSScriptRoot\Hook.as"
if ($LASTEXITCODE -ne 0) { throw "Hook build failed: $LASTEXITCODE" }
"Built: $Output"
