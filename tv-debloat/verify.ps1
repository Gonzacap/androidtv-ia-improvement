<#
.SYNOPSIS
  Verificación tras una tarea: ADB, pantalla de inicio (+captura), acceso a Ajustes y apps del usuario.
  Solo pulsa teclas (HOME/BACK) y abre Ajustes; no cambia configuración.
.EXAMPLE
  .\verify.ps1 -Tag tarea1
  .\verify.ps1 -Tag final -LaunchApps   # además abre cada app del usuario
  .\verify.ps1 -Tag tarea1 -RunDir runs\mi-tv-20261115
#>
param(
    [Parameter(Mandatory)][string]$Tag,
    [string]$Serial = '',
    [string]$ConfigPath = '',
    [string]$RunDir = '',
    [switch]$LaunchApps
)

$commonPath = Join-Path $PSScriptRoot 'lib\common.ps1'
if (-not (Test-Path $commonPath)) {
    $commonPath = Join-Path (Get-Location) 'tv-debloat\lib\common.ps1'
}
. $commonPath

$config = $null
try { $config = Get-TvConfig -ConfigPath $ConfigPath -RunDir $RunDir } catch { }
# Sin -RunDir: ejecución más reciente del alias (no una carpeta nueva con la fecha de hoy).
$runDirResolved = Get-RunDir -Config $config -RunDir $RunDir -ConfigPath $ConfigPath -CreateDirectory
if (-not $config) { $config = Get-TvConfig -RunDir $runDirResolved }
$tvSerial = Get-TvSerial -Config $config -Serial $Serial

$userApps = if ($config.KeepApps) { $config.KeepApps } else { @() }
$launcherCandidates = if ($config.LauncherCandidates) { $config.LauncherCandidates } else { @() }

$fail = 0
function Check([bool]$ok, [string]$msg) {
    if ($ok) {
        Write-Host "OK     $msg" -ForegroundColor Green
    } else {
        Write-Host "FALLO  $msg" -ForegroundColor Red
        $script:fail++
    }
}

function Resumed {
    $out = (Invoke-TvAdb -AdbArgs @('shell', "dumpsys activity activities | grep -m1 mResumedActivity") -Serial $tvSerial).StdOut
    ($out -replace '.*u0 (\S+).*', '$1').Trim()
}

$state = (Invoke-TvAdb -AdbArgs @('get-state') -Serial $tvSerial).StdOut.Trim()
Check ($state -eq 'device') "adb: $tvSerial en estado '$state'"

Invoke-TvAdb -AdbArgs @('shell', 'input', 'keyevent', 'KEYCODE_HOME') -Serial $tvSerial | Out-Null
Start-Sleep 4
$homeAct = Resumed
$expectedHome = ((Invoke-TvAdb -AdbArgs @('shell', 'cmd', 'package', 'resolve-activity', '--brief', '-a', 'android.intent.action.MAIN', '-c', 'android.intent.category.HOME') -Serial $tvSerial).StdOut -split "`r?`n" | Select-Object -Last 1).Trim()
Check ($homeAct -eq $expectedHome) "Inicio abre '$homeAct' (inicio predeterminado: '$expectedHome')"

$screenDir = Join-Path $runDirResolved 'screenshots'
if (-not (Test-Path $screenDir)) { New-Item -ItemType Directory -Force $screenDir | Out-Null }
# Las capturas pueden mostrar contenido personal: solo el usuario actual y SYSTEM.
if (-not (Protect-TvDir $screenDir)) { Write-Host "AVISO  no se pudieron restringir los permisos de $screenDir" -ForegroundColor Yellow }
$shot = Join-Path $screenDir "$Tag-inicio.png"

Invoke-TvAdb -AdbArgs @('shell', 'screencap', '-p', '/sdcard/verify_tmp.png') -Serial $tvSerial | Out-Null
Invoke-TvAdb -AdbArgs @('pull', '/sdcard/verify_tmp.png', $shot) -Serial $tvSerial | Out-Null
Invoke-TvAdb -AdbArgs @('shell', 'rm', '-f', '/sdcard/verify_tmp.png') -Serial $tvSerial | Out-Null
$size = if (Test-Path $shot) { (Get-Item $shot).Length } else { 0 }
Check ($size -gt 1000) "captura $shot ($size bytes)"

Invoke-TvAdb -AdbArgs @('shell', 'am', 'start', '-a', 'android.settings.SETTINGS') -Serial $tvSerial | Out-Null
Start-Sleep 4
$set = Resumed
Check ($set -like 'com.android.tv.settings/*') "Ajustes se abre ('$set')"
Invoke-TvAdb -AdbArgs @('shell', 'input', 'keyevent', 'KEYCODE_HOME') -Serial $tvSerial | Out-Null
Start-Sleep 2

$installed = ((Invoke-TvAdb -AdbArgs @('shell', 'pm', 'list', 'packages') -Serial $tvSerial).StdOut -split "`r?`n") -replace '^package:', ''
$disabled = ((Invoke-TvAdb -AdbArgs @('shell', 'pm', 'list', 'packages', '-d') -Serial $tvSerial).StdOut -split "`r?`n") -replace '^package:', ''

foreach ($a in $userApps) {
    Check (($installed -contains $a) -and ($disabled -notcontains $a)) "$a instalada y habilitada"
    if ($LaunchApps -and ($launcherCandidates -notcontains $a)) {
        Invoke-TvAdb -AdbArgs @('shell', 'monkey', '-p', $a, '-c', 'android.intent.category.LEANBACK_LAUNCHER', '1') -Serial $tvSerial | Out-Null
        Start-Sleep 8
        $r = Resumed
        Check ($r -like "$a/*") "$a se abre ('$r')"
        Invoke-TvAdb -AdbArgs @('shell', 'input', 'keyevent', 'KEYCODE_HOME') -Serial $tvSerial | Out-Null
        Start-Sleep 2
    }
}

if ($fail) {
    Write-Host "Verificación '$Tag': $fail fallo(s)" -ForegroundColor Red
    exit 1
}
Write-Host "Verificación '$Tag': todo OK" -ForegroundColor Green
