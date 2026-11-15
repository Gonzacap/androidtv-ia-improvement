<#
.SYNOPSIS
  Auditoría de SOLO LECTURA del televisor por ADB. No modifica nada en el dispositivo.
.DESCRIPTION
  Guarda cada consulta en un archivo separado dentro de before\ o after\, con
  comando, fecha/hora, código de salida y errores (stderr). Los archivos pueden
  contener identificadores (número de serie, android_id, MAC Bluetooth), por lo
  que la carpeta de salida queda con permisos solo para el usuario actual.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\audit.ps1 -Stage before
  powershell -ExecutionPolicy Bypass -File .\audit.ps1 -Stage before -ConfigPath ..\config.psd1
#>
[CmdletBinding()]
param(
    [ValidateSet('before', 'baseline', 'after')] [string]$Stage = 'before',
    [string]$Serial = '',
    [string]$ConfigPath = '',
    [string]$RunDir = ''
)
$ErrorActionPreference = 'Stop'

$commonPath = Join-Path $PSScriptRoot 'lib\common.ps1'
if (-not (Test-Path $commonPath)) {
    $commonPath = Join-Path (Get-Location) 'tv-debloat\lib\common.ps1'
}
. $commonPath

$config = Get-TvConfig -ConfigPath $ConfigPath -RunDir $RunDir
$runDirResolved = Get-RunDir -Config $config -RunDir $RunDir -ConfigPath $ConfigPath -CreateDirectory
$tvSerial = Get-TvSerial -Config $config -Serial $Serial

# 'baseline' = medida de referencia tras reiniciar, antes de los cambios (before\post-reboot).
$outDir = if ($Stage -eq 'baseline') { Join-Path $runDirResolved 'before\post-reboot' } else { Join-Path $runDirResolved $Stage }
New-Item -ItemType Directory -Force $outDir | Out-Null
$logFile = Join-Path $outDir 'audit-log.txt'

function Write-Log([string]$Message) {
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    Write-TvUtf8File -Path $logFile -Content ($line + [Environment]::NewLine) -Append
    Write-Host $line
}

# Archivo, argumentos de adb. Las consultas con '-s' se dirigen solo a este televisor.
$queries = @(
    @('01-adb-devices.txt',            @('devices', '-l')),
    @('02-getprop.txt',                @('-s', $tvSerial, 'shell', 'getprop')),
    @('03-packages-all-f.txt',         @('-s', $tvSerial, 'shell', 'pm', 'list', 'packages', '-f')),
    @('04-packages-disabled.txt',      @('-s', $tvSerial, 'shell', 'pm', 'list', 'packages', '-d')),
    @('05-settings-global.txt',        @('-s', $tvSerial, 'shell', 'settings', 'list', 'global')),
    @('06-settings-secure.txt',        @('-s', $tvSerial, 'shell', 'settings', 'list', 'secure')),
    @('07-settings-system.txt',        @('-s', $tvSerial, 'shell', 'settings', 'list', 'system')),
    @('08-dumpsys-meminfo.txt',        @('-s', $tvSerial, 'shell', 'dumpsys', 'meminfo')),
    # Consultas adicionales de solo lectura para identificar paquetes y medir.
    @('09-packages-system.txt',        @('-s', $tvSerial, 'shell', 'pm', 'list', 'packages', '-s')),
    @('10-packages-third-party.txt',   @('-s', $tvSerial, 'shell', 'pm', 'list', 'packages', '-3')),
    @('11-packages-versions.txt',      @('-s', $tvSerial, 'shell', 'pm', 'list', 'packages', '--show-versioncode', '-i')),
    @('12-home-activities.txt',        @('-s', $tvSerial, 'shell', 'cmd', 'package', 'query-activities', '--brief', '-a', 'android.intent.action.MAIN', '-c', 'android.intent.category.HOME')),
    @('13-home-resolved.txt',          @('-s', $tvSerial, 'shell', 'cmd', 'package', 'resolve-activity', '--brief', '-a', 'android.intent.action.MAIN', '-c', 'android.intent.category.HOME')),
    @('14-proc-meminfo.txt',           @('-s', $tvSerial, 'shell', 'cat', '/proc/meminfo')),
    @('15-uptime.txt',                 @('-s', $tvSerial, 'shell', 'uptime')),
    @('16-ps.txt',                     @('-s', $tvSerial, 'shell', 'ps', '-A', '-o', 'PID,USER,RSS,NAME')),
    @('17-df.txt',                     @('-s', $tvSerial, 'shell', 'df', '-h')),
    @('18-leanback-launchers.txt',     @('-s', $tvSerial, 'shell', 'cmd', 'package', 'query-activities', '--brief', '-a', 'android.intent.action.MAIN', '-c', 'android.intent.category.LEANBACK_LAUNCHER')),
    @('19-focus.txt',                  @('-s', $tvSerial, 'shell', 'dumpsys', 'activity', 'activities', '|', 'grep', '-E', "'mResumedActivity|topResumedActivity'")),
    @('20-diskstats.txt',              @('-s', $tvSerial, 'shell', 'dumpsys', 'diskstats'))
)

Write-Log "=== Auditoría '$Stage' iniciada. Dispositivo: $tvSerial ==="
$state = Invoke-TvAdb -AdbArgs @('get-state') -Serial $tvSerial
if ($state.StdOut.Trim() -ne 'device') {
    Write-Log "ERROR: el dispositivo no está en estado 'device' (salida: '$($state.StdOut.Trim())' $($state.StdErr.Trim()))"
    exit 1
}

$errors = 0
foreach ($q in $queries) {
    $file = Join-Path $outDir $q[0]
    $cmdText = 'adb ' + ($q[1] -join ' ')
    $start = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $r = Invoke-TvAdb -AdbArgs $q[1] -Raw -NoTrim
    $end = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $header = @(
        "# Comando: $cmdText",
        "# Inicio:  $start",
        "# Fin:     $end",
        "# Código de salida: $($r.ExitCode)",
        "# stderr: $(if ($r.StdErr.Trim()) { $r.StdErr.Trim() } else { '(vacío)' })",
        '# ----------------------------------------------------------------'
    ) -join "`n"
    Write-TvUtf8File -Path $file -Content ($header + "`n" + $r.StdOut)
    if ($r.ExitCode -ne 0 -or $r.StdErr.Trim()) {
        $errors++
        Write-Log "AVISO  $($q[0]): código $($r.ExitCode); stderr: $($r.StdErr.Trim())"
    } else {
        Write-Log "OK     $($q[0]) ($(($r.StdOut -split "`n").Count) líneas)"
    }
}

# Valores de animación: registro explícito ('null' = no definido, Android usa 1.0 por defecto).
$anim = [ordered]@{}
foreach ($k in 'window_animation_scale', 'transition_animation_scale', 'animator_duration_scale') {
    $r = Invoke-TvAdb -AdbArgs @('shell', 'settings', 'get', 'global', $k) -Serial $tvSerial
    if ($r.ExitCode -ne 0) { $errors++; Write-Log "AVISO  no se pudo leer $k : $($r.StdErr.Trim())" }
    $anim[$k] = $r.StdOut.Trim()
}
$anim['_capturado'] = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
Write-TvUtf8File -Path (Join-Path $outDir 'animation-scales.json') -Content ($anim | ConvertTo-Json)
Write-Log ("Animaciones: " + (($anim.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join '; '))

# Permisos: solo el usuario actual (y SYSTEM) puede leer la carpeta de auditoría.
$me = "$env:USERDOMAIN\$env:USERNAME"
# Primero la carpeta (sin herencia); luego los archivos heredan de ella. No usar /T con
# (OI)(CI) en archivos: deja su lista de permisos vacía.
& icacls $outDir /inheritance:r /grant:r "${me}:(OI)(CI)F" /grant:r "*S-1-5-18:(OI)(CI)F" /Q | Out-Null
if ($LASTEXITCODE -eq 0) { & icacls (Join-Path $outDir '*') /reset /T /Q | Out-Null }
if ($LASTEXITCODE -ne 0) { $errors++; Write-Log "AVISO  icacls devolvió $LASTEXITCODE al proteger $outDir" }
else { Write-Log "Permisos de $outDir restringidos a $me y SYSTEM." }

Write-Log "=== Auditoría '$Stage' terminada con $errors aviso(s). ==="
