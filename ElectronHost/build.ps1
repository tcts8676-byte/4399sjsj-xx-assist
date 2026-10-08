# Build 麦芽糖登录器 (Electron 11 / Chromium 87) Windows ia32 目录 + zip
# 用法: .\build.ps1   或   npm run dist
$ErrorActionPreference = 'Stop'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir   = Split-Path -Parent $ScriptDir
$AppName   = '麦芽糖登录器'
$BuildDir  = Join-Path $ScriptDir 'build'
# PPAPI Flash 插件只有 32 位（Adobe 官方 Windows PPAPI 仅发布 ia32，
# resources/flash/pepflashplayer.dll 为 x86），Electron 必须走 ia32 构建，
# 保证进程内插件与浏览器同架构。
$Arch      = 'ia32'
$Version   = (Get-Content (Join-Path $ScriptDir 'package.json') -Raw -Encoding UTF8 | ConvertFrom-Json).version

Set-Location $ScriptDir

Write-Host '==> Checking dependencies'
if (-not (Test-Path (Join-Path $ScriptDir 'node_modules\electron'))) {
  npm install
  if ($LASTEXITCODE -ne 0) { throw "npm install failed ($LASTEXITCODE)" }
}

# Seed accounts.json (same behavior as the old build.sh)
if ((Test-Path (Join-Path $RootDir 'output\accounts.json')) -and
    -not (Test-Path (Join-Path $ScriptDir 'resources\accounts.json'))) {
  Copy-Item (Join-Path $RootDir 'output\accounts.json') (Join-Path $ScriptDir 'resources\accounts.json')
}

if (-not (Test-Path (Join-Path $ScriptDir 'resources\flash\pepflashplayer.dll'))) {
  Write-Warning '未找到 Flash 插件 resources\flash\pepflashplayer.dll —— 应用仍会构建，但游戏画面无法显示'
}

Write-Host "==> Packaging (electron-packager, platform=win32, arch=$Arch, version=$Version)"
if (Test-Path $BuildDir) { Remove-Item $BuildDir -Recurse -Force }

$packagerArgs = @(
  'electron-packager', '.', $AppName,
  '--platform=win32', "--arch=$Arch", "--out=$BuildDir", '--overwrite',
  "--app-version=$Version",
  "--icon=$(Join-Path $RootDir 'icon.ico')",
  '--extra-resource=resources/flash',
  '--win32metadata.CompanyName=maiyatang',
  '--win32metadata.ProductName=麦芽糖登录器',
  '--win32metadata.FileDescription=4399 神将世界登录启动器',
  '--ignore=^/build$',
  '--ignore=^/vercheck\.js$',
  # 开发工具不入包；flashsource/（SWF 本地资源仓库）保持打包，进应用根目录
  '--ignore=^/tools$'
)
& npx @packagerArgs
if ($LASTEXITCODE -ne 0) { throw "electron-packager failed ($LASTEXITCODE)" }

# electron-packager 输出结构: <out>/<name>-win32-<arch>/<name>.exe
$AppDir = Get-ChildItem -Path $BuildDir -Directory -Filter "$AppName-win32-*" |
          Select-Object -First 1
if (-not $AppDir) { throw "打包失败: 未找到 $AppName-win32-$Arch" }
$Exe = Join-Path $AppDir.FullName "$AppName.exe"
if (-not (Test-Path $Exe)) { throw "打包失败: 未找到 $Exe" }

$ZipName  = "$AppName-Chromium87-Windows.zip"
$ZipPath  = Join-Path $BuildDir $ZipName
$RootZip  = Join-Path $RootDir $ZipName
if (Test-Path $ZipPath)  { Remove-Item $ZipPath -Force }
if (Test-Path $RootZip)  { Remove-Item $RootZip -Force }

# tar (Windows 10+ 自带) 写 zip 能正确保留 UTF-8 文件名；失败时回退 Compress-Archive
$zipped = $false
if (Get-Command tar.exe -ErrorAction SilentlyContinue) {
  & tar.exe -a -c -f $ZipPath -C $BuildDir $AppDir.Name
  $zipped = ($LASTEXITCODE -eq 0) -and (Test-Path $ZipPath)
}
if (-not $zipped) {
  Compress-Archive -Path $AppDir.FullName -DestinationPath $ZipPath
}
Copy-Item $ZipPath $RootZip -Force

Write-Host ''
Write-Host "Built: $Exe"
Write-Host "Zip:   $ZipPath"
Write-Host "Zip:   $RootZip"
Write-Host "Run:   `"$Exe`""
