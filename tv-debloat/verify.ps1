<#
.SYNOPSIS
  Verificación tras una tarea: ADB, pantalla de inicio (+captura), acceso a Ajustes y apps del usuario.
  Solo pulsa teclas (HOME/BACK) y abre Ajustes; no cambia configuración.
.EXAMPLE
  .\verify.ps1 -Tag tarea1
  .\verify.ps1 -Tag final -LaunchApps   # además abre cada app del usuario
#>
param(
    [Parameter(Mandatory)][string]$Tag,
    [string]$Serial = '{{YOUR_TV_IP}}:{{PUERTO_TV}}',
    [switch]$LaunchApps
)
$userApps = 'com.google.android.youtube.tv', 'com.amazon.amazonvideo.livingroom', 'com.crunchyroll.crunchyroid', 'com.stremio.one', 'me.efesser.flauncher'
$fail = 0
function Check([bool]$ok, [string]$msg) { if ($ok) { Write-Host "OK     $msg" -ForegroundColor Green } else { Write-Host "FALLO  $msg" -ForegroundColor Red; $script:fail++ } }
function Resumed { ((adb -s $Serial shell "dumpsys activity activities | grep -m1 mResumedActivity") -replace '.*u0 (\S+).*', '$1').Trim() }

$state = (adb -s $Serial get-state).Trim()
Check ($state -eq 'device') "adb: $Serial en estado '$state'"

adb -s $Serial shell input keyevent KEYCODE_HOME | Out-Null; Start-Sleep 4
$homeAct = Resumed
$expectedHome = ((adb -s $Serial shell cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME) | Select-Object -Last 1).Trim()
Check ($homeAct -eq $expectedHome) "Inicio abre '$homeAct' (inicio predeterminado: '$expectedHome')"

$shot = Join-Path $PSScriptRoot "screenshots\$Tag-inicio.png"
adb -s $Serial shell screencap -p /sdcard/verify_tmp.png | Out-Null
adb -s $Serial pull /sdcard/verify_tmp.png $shot 2>$null | Out-Null
adb -s $Serial shell rm -f /sdcard/verify_tmp.png | Out-Null
$size = if (Test-Path $shot) { (Get-Item $shot).Length } else { 0 }
Check ($size -gt 1000) "captura $shot ($size bytes)"

adb -s $Serial shell am start -a android.settings.SETTINGS | Out-Null; Start-Sleep 4
$set = Resumed
Check ($set -like 'com.android.tv.settings/*') "Ajustes se abre ('$set')"
adb -s $Serial shell input keyevent KEYCODE_HOME | Out-Null; Start-Sleep 2

$installed = (adb -s $Serial shell pm list packages) -replace '^package:', ''
$disabled = (adb -s $Serial shell pm list packages -d) -replace '^package:', ''
foreach ($a in $userApps) {
    Check (($installed -contains $a) -and ($disabled -notcontains $a)) "$a instalada y habilitada"
    if ($LaunchApps -and $a -ne 'me.efesser.flauncher') {
        adb -s $Serial shell monkey -p $a -c android.intent.category.LEANBACK_LAUNCHER 1 2>$null | Out-Null; Start-Sleep 8
        $r = Resumed
        Check ($r -like "$a/*") "$a se abre ('$r')"
        adb -s $Serial shell input keyevent KEYCODE_HOME | Out-Null; Start-Sleep 2
    }
}
if ($fail) { Write-Host "Verificación '$Tag': $fail fallo(s)" -ForegroundColor Red; exit 1 }
Write-Host "Verificación '$Tag': todo OK" -ForegroundColor Green
