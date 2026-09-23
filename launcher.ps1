param([int]$Port = 0)
$ErrorActionPreference = 'Continue'
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$logFile = Join-Path $dir "game_log_$Port.txt"
$ocxPath = Join-Path $dir 'Flash32_34_0_0_380.ocx'

$clsid = '{D27CDB6E-AE6D-11cf-96B8-444553540000}'
$sysReg = "HKLM:\SOFTWARE\Wow6432Node\Classes\CLSID\$clsid\InprocServer32"
$userReg = "Registry::HKEY_CURRENT_USER\Software\Classes\CLSID\$clsid\InprocServer32"

$sysFlash = (Get-ItemProperty $sysReg -ErrorAction SilentlyContinue).'(default)'
$userFlash = (Get-ItemProperty $userReg -ErrorAction SilentlyContinue).'(default)'

if ($sysFlash -and (Test-Path $sysFlash)) {
    Write-Host "Using system Flash: $sysFlash"
} elseif (Test-Path $ocxPath) {
    if ($userFlash -eq $ocxPath) {
        Write-Host "Flash already registered (skip)"
    } else {
        Write-Host "Registering Flash OCX..."
        $proc = Start-Process regsvr32 -ArgumentList "/s `"$ocxPath`"" -Wait -PassThru -WindowStyle Hidden -ErrorAction SilentlyContinue
        if ($proc.ExitCode -ne 0) {
            New-Item -Path "HKCU:\Software\Classes\CLSID\$clsid\InprocServer32" -Force | Out-Null
            Set-ItemProperty -Path "HKCU:\Software\Classes\CLSID\$clsid\InprocServer32" -Name '(default)' -Value $ocxPath
            Set-ItemProperty -Path "HKCU:\Software\Classes\CLSID\$clsid\InprocServer32" -Name 'ThreadingModel' -Value 'Both'
            New-Item -Path "HKCU:\Software\Classes\CLSID\$clsid\ProgID" -Force | Out-Null
            Set-ItemProperty -Path "HKCU:\Software\Classes\CLSID\$clsid\ProgID" -Name '(default)' -Value 'ShockwaveFlash.ShockwaveFlash'
            Write-Host "Flash registered via registry"
        } else {
            Write-Host "Flash registered via regsvr32"
        }
    }
} else {
    Write-Host "WARNING: No Flash OCX found!"
}

if (Test-Path $logFile) { Remove-Item $logFile -Force -ErrorAction SilentlyContinue }

try {
    $hostArgs = @{ User = '40019230082810'; Log = $logFile }
    if ($Port -gt 0) { $hostArgs['Port'] = $Port }
    . (Join-Path $dir 'sjsj_host_clean.ps1') @hostArgs
} catch {
    Write-Host "Error: $_"
}

if ($ocxPath -and -not $sysFlash) {
    Remove-Item -Path "HKCU:\Software\Classes\CLSID\$clsid" -Recurse -Force -ErrorAction SilentlyContinue
}
