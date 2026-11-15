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
#>
[CmdletBinding()]
param(
    [ValidateSet('before', 'baseline', 'after')] [string]$Stage = 'before',
    [string]$Serial = '{{YOUR_TV_IP}}:{{PUERTO_TV}}'
)
$ErrorActionPreference = 'Stop'

# 'baseline' = medida de referencia tras reiniciar, antes de los cambios (before\post-reboot).
$outDir = if ($Stage -eq 'baseline') { Join-Path $PSScriptRoot 'before\post-reboot' } else { Join-Path $PSScriptRoot $Stage }
New-Item -ItemType Directory -Force $outDir | Out-Null
$logFile = Join-Path $outDir 'audit-log.txt'
$utf8 = New-Object System.Text.UTF8Encoding($false)   # para leer la salida de adb
$utf8Bom = New-Object System.Text.UTF8Encoding($true) # para los archivos (PowerShell 5.1 los lee bien)

function Write-Log([string]$Message) {
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    [IO.File]::AppendAllText($logFile, $line + [Environment]::NewLine, $utf8Bom)
    Write-Host $line
}

function Invoke-Adb([string[]]$AdbArgs) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'adb'
    $psi.Arguments = ($AdbArgs | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' '
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = $utf8
    $psi.StandardErrorEncoding = $utf8
    $p = [Diagnostics.Process]::Start($psi)
    $out = $p.StandardOutput.ReadToEndAsync()
    $err = $p.StandardError.ReadToEndAsync()
    $p.WaitForExit()
    [pscustomobject]@{ ExitCode = $p.ExitCode; StdOut = $out.Result; StdErr = $err.Result }
}

# Archivo, argumentos de adb. Las consultas con '-s' se dirigen solo a este televisor.
$queries = @(
    @('01-adb-devices.txt',            @('devices', '-l')),
    @('02-getprop.txt',                @('-s', $Serial, 'shell', 'getprop')),
    @('03-packages-all-f.txt',         @('-s', $Serial, 'shell', 'pm', 'list', 'packages', '-f')),
    @('04-packages-disabled.txt',      @('-s', $Serial, 'shell', 'pm', 'list', 'packages', '-d')),
    @('05-settings-global.txt',        @('-s', $Serial, 'shell', 'settings', 'list', 'global')),
    @('06-settings-secure.txt',        @('-s', $Serial, 'shell', 'settings', 'list', 'secure')),
    @('07-settings-system.txt',        @('-s', $Serial, 'shell', 'settings', 'list', 'system')),
    @('08-dumpsys-meminfo.txt',        @('-s', $Serial, 'shell', 'dumpsys', 'meminfo')),
    # Consultas adicionales de solo lectura para identificar paquetes y medir.
    @('09-packages-system.txt',        @('-s', $Serial, 'shell', 'pm', 'list', 'packages', '-s')),
    @('10-packages-third-party.txt',   @('-s', $Serial, 'shell', 'pm', 'list', 'packages', '-3')),
    @('11-packages-versions.txt',      @('-s', $Serial, 'shell', 'pm', 'list', 'packages', '--show-versioncode', '-i')),
    @('12-home-activities.txt',        @('-s', $Serial, 'shell', 'cmd', 'package', 'query-activities', '--brief', '-a', 'android.intent.action.MAIN', '-c', 'android.intent.category.HOME')),
    @('13-home-resolved.txt',          @('-s', $Serial, 'shell', 'cmd', 'package', 'resolve-activity', '--brief', '-a', 'android.intent.action.MAIN', '-c', 'android.intent.category.HOME')),
    @('14-proc-meminfo.txt',           @('-s', $Serial, 'shell', 'cat', '/proc/meminfo')),
    @('15-uptime.txt',                 @('-s', $Serial, 'shell', 'uptime')),
    @('16-ps.txt',                     @('-s', $Serial, 'shell', 'ps', '-A', '-o', 'PID,USER,RSS,NAME')),
    @('17-df.txt',                     @('-s', $Serial, 'shell', 'df', '-h')),
    @('18-leanback-launchers.txt',     @('-s', $Serial, 'shell', 'cmd', 'package', 'query-activities', '--brief', '-a', 'android.intent.action.MAIN', '-c', 'android.intent.category.LEANBACK_LAUNCHER')),
    @('19-focus.txt',                  @('-s', $Serial, 'shell', 'dumpsys', 'activity', 'activities', '|', 'grep', '-E', "'mResumedActivity|topResumedActivity'")),
    @('20-diskstats.txt',              @('-s', $Serial, 'shell', 'dumpsys', 'diskstats'))
)

Write-Log "=== Auditoría '$Stage' iniciada. Dispositivo: $Serial ==="
$state = Invoke-Adb @('-s', $Serial, 'get-state')
if ($state.StdOut.Trim() -ne 'device') {
    Write-Log "ERROR: el dispositivo no está en estado 'device' (salida: '$($state.StdOut.Trim())' $($state.StdErr.Trim()))"
    exit 1
}

$errors = 0
foreach ($q in $queries) {
    $file = Join-Path $outDir $q[0]
    $cmdText = 'adb ' + ($q[1] -join ' ')
    $start = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $r = Invoke-Adb $q[1]
    $end = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $header = @(
        "# Comando: $cmdText",
        "# Inicio:  $start",
        "# Fin:     $end",
        "# Código de salida: $($r.ExitCode)",
        "# stderr: $(if ($r.StdErr.Trim()) { $r.StdErr.Trim() } else { '(vacío)' })",
        '# ----------------------------------------------------------------'
    ) -join "`n"
    [IO.File]::WriteAllText($file, $header + "`n" + $r.StdOut, $utf8Bom)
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
    $r = Invoke-Adb @('-s', $Serial, 'shell', 'settings', 'get', 'global', $k)
    if ($r.ExitCode -ne 0) { $errors++; Write-Log "AVISO  no se pudo leer $k : $($r.StdErr.Trim())" }
    $anim[$k] = $r.StdOut.Trim()
}
$anim['_capturado'] = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
[IO.File]::WriteAllText((Join-Path $outDir 'animation-scales.json'), ($anim | ConvertTo-Json), $utf8Bom)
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
