<#
.SYNOPSIS
  Funciones para aplicar UN cambio reversible al televisor y registrarlo de inmediato.
.DESCRIPTION
  Uso (dot-source):  . .\tvchange.ps1
    Disable-TvPackage com.ejemplo.paquete -Reason 'motivo'
    Set-TvSetting global window_animation_scale 0.5 -Reason 'motivo'
    Set-TvAppOp com.spotify.tv.android RUN_ANY_IN_BACKGROUND ignore -Reason 'motivo'
    Set-TvHome me.efesser.flauncher/.MainActivity -Reason 'motivo'

  Cada cambio se anota en changes.csv (lo lee restore.ps1), disabled.txt y DEBLOAT-LOG.md
  dentro de la carpeta de ejecución de la tanda activa.
  Solo usa 'pm disable-user --user 0' y 'settings put'. Nunca desinstala.

  ADVERTENCIA DE CONCURRENCIA:
  No ejecutes este script ni invoques sus funciones en paralelo desde múltiples terminales o procesos.
#>

$commonPath = Join-Path $PSScriptRoot 'lib\common.ps1'
if (-not (Test-Path $commonPath)) {
    $commonPath = Join-Path (Get-Location) 'tv-debloat\lib\common.ps1'
}
. $commonPath

function Initialize-TvChange {
    [CmdletBinding()]
    param(
        [string]$ConfigPath = '',
        [string]$RunDir = '',
        [string]$Serial = ''
    )
    $script:TvConfig = $null
    try { $script:TvConfig = Get-TvConfig -ConfigPath $ConfigPath -RunDir $RunDir } catch { }
    # Sin -RunDir: ejecución más reciente del alias, para no repartir el registro entre días.
    $script:TvRunDir = Get-RunDir -Config $script:TvConfig -RunDir $RunDir -ConfigPath $ConfigPath -CreateDirectory
    if (-not $script:TvConfig) { $script:TvConfig = Get-TvConfig -RunDir $script:TvRunDir }
    $script:TvSerial = Get-TvSerial -Config $script:TvConfig -Serial $Serial
}

# Estado del registro según el efecto real: si el valor no cambió respecto del original,
# el cambio no tuvo efecto y restore.ps1 no debe intentar revertirlo.
function Get-TvLedgerStatus([string]$Original, [string]$Now) {
    if ($Now -eq $Original) { 'failed-no-effect' } else { 'applied' }
}

try {
    Initialize-TvChange
} catch {
    # Inicialización diferida si config.psd1 aún no está configurado al dot-sourcer
}

function Add-TvLedger($Kind, $Namespace, $Target, $Original, $Applied, $Command, $Revert, $Output, $Result, $Reason, $Status = 'applied') {
    if (-not $script:TvRunDir) {
        Initialize-TvChange
    }

    $csv = Join-Path $script:TvRunDir 'changes.csv'
    $csvDir = Split-Path -Parent $csv
    if ($csvDir -and -not (Test-Path $csvDir)) {
        New-Item -ItemType Directory -Force $csvDir | Out-Null
    }

    # Bloqueo atómico de archivo para cálculo de Id y registro consistente
    $lockFile = Join-Path $script:TvRunDir '.changes.lock'
    $fs = [System.IO.File]::Open($lockFile, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
    try {
        $id = 1
        if (Test-Path $csv) {
            $existing = @(Import-Csv $csv)
            $ids = @($existing | ForEach-Object { [int]$_.Id })
            if ($ids.Count -gt 0) {
                $id = ($ids | Measure-Object -Maximum).Maximum + 1
            }
        } else {
            $header = '"Id","Timestamp","Kind","Namespace","Target","OriginalValue","AppliedValue","Command","RevertCommand","Status"'
            Write-TvUtf8File -Path $csv -Content ($header + "`r`n") -NoBom
        }

        $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        $row = [pscustomobject]@{
            Id            = $id
            Timestamp     = $ts
            Kind          = $Kind
            Namespace     = $Namespace
            Target        = $Target
            OriginalValue = $Original
            AppliedValue  = $Applied
            Command       = $Command
            RevertCommand = $Revert
            Status        = $Status
        }
        $line = ($row | ConvertTo-Csv -NoTypeInformation | Select-Object -Skip 1)
        Write-TvUtf8File -Path $csv -Content ($line + "`r`n") -Append -NoBom

        $logPath = Join-Path $script:TvRunDir 'DEBLOAT-LOG.md'
        if (-not (Test-Path $logPath)) {
            $logHeader = @(
                "# Registro de optimización",
                "",
                "| # | Fecha y hora | Paquete / ajuste | Comando | Salida | Resultado | Reversión |",
                "|---|--------------|------------------|---------|--------|-----------|-----------|"
            ) -join "`r`n"
            Write-TvUtf8File -Path $logPath -Content ($logHeader + "`r`n") -NoBom
        }
        $md = "| $id | $ts | ``$Target`` | ``$Command`` | $($Output -replace '\|','/' -replace "`r?`n",' ') | $Result | ``$Revert`` |"
        Write-TvUtf8File -Path $logPath -Content ($md + "`r`n") -Append -NoBom
        Write-Host "Registrado #$id $Target ($Reason): $Result"
    } finally {
        $fs.Close()
        $fs.Dispose()
        if (Test-Path $lockFile) { Remove-Item -Force $lockFile -ErrorAction SilentlyContinue }
    }
}

function Get-TvDisabled {
    ((Invoke-TvAdb -AdbArgs @('shell', 'pm', 'list', 'packages', '-d') -Serial $script:TvSerial).StdOut -split "`r?`n") -replace '^package:', ''
}

function Disable-TvPackage([Parameter(Mandatory)][string]$Package, [Parameter(Mandatory)][string]$Reason) {
    if (-not $script:TvSerial) { Initialize-TvChange }
    $installed = ((Invoke-TvAdb -AdbArgs @('shell', 'pm', 'list', 'packages') -Serial $script:TvSerial).StdOut -split "`r?`n") -replace '^package:', ''
    if ($installed -notcontains $Package) { throw "$Package no está instalado; no se toca." }
    if ((Get-TvDisabled) -contains $Package) { Write-Host "$Package ya estaba deshabilitado; no se registra."; return }
    $cmd = "pm disable-user --user 0 $Package"
    $r = Invoke-TvAdb -AdbArgs @('shell', 'pm', 'disable-user', '--user', '0', $Package) -Serial $script:TvSerial
    $isDisabled = (Get-TvDisabled) -contains $Package
    $ok = ($r.ExitCode -eq 0) -and $isDisabled
    $result = if ($ok) { 'OK (verificado en pm list packages -d)' } else { "FALLO (código $($r.ExitCode))" }
    $status = if ($isDisabled) { 'applied' } else { 'failed-no-effect' }
    Add-TvLedger 'package' '' $Package 'enabled' 'disabled-user' $cmd "pm enable --user 0 $Package" "$($r.StdOut) $($r.StdErr)".Trim() $result $Reason $status
    if ($isDisabled) {
        Write-TvUtf8File -Path (Join-Path $script:TvRunDir 'disabled.txt') -Content "$Package`r`n" -Append -NoBom
    }
    if (-not $ok) {
        throw "No se pudo deshabilitar $Package : $($r.StdOut) $($r.StdErr)"
    }
}

function Get-TvAppOp([string]$Package, [string]$Op) {
    if (-not $script:TvSerial) { Initialize-TvChange }
    $raw = (Invoke-TvAdb -AdbArgs @('shell', 'cmd', 'appops', 'get', $Package, $Op) -Serial $script:TvSerial).StdOut
    if ($raw -match "${Op}:\s*(\w+)") { $matches[1] } else { 'default' }
}

function Set-TvAppOp([Parameter(Mandatory)][string]$Package, [Parameter(Mandatory)][string]$Op,
                     [Parameter(Mandatory)][ValidateSet('ignore', 'deny', 'allow', 'default')][string]$Mode,
                     [Parameter(Mandatory)][string]$Reason) {
    if (-not $script:TvSerial) { Initialize-TvChange }
    $orig = Get-TvAppOp $Package $Op
    if ($orig -eq $Mode) { Write-Host "appops $Package $Op ya vale $Mode; no se registra."; return }
    $cmd = "cmd appops set $Package $Op $Mode"
    $r = Invoke-TvAdb -AdbArgs @('shell', 'cmd', 'appops', 'set', $Package, $Op, $Mode) -Serial $script:TvSerial
    $now = Get-TvAppOp $Package $Op
    $ok = ($r.ExitCode -eq 0) -and ($now -eq $Mode)
    $result = if ($ok) { "OK ($orig -> $now)" } else { "FALLO (código $($r.ExitCode), valor actual $now)" }
    Add-TvLedger 'appops' $Op $Package $orig $Mode $cmd "cmd appops set $Package $Op $orig" "$($r.StdOut) $($r.StdErr)".Trim() $result $Reason (Get-TvLedgerStatus $orig $now)
    if (-not $ok) { throw "No se pudo cambiar appops $Package $Op" }
}

function Get-TvHome {
    if (-not $script:TvSerial) { Initialize-TvChange }
    ((Invoke-TvAdb -AdbArgs @('shell', 'cmd', 'package', 'resolve-activity', '--brief', '-a', 'android.intent.action.MAIN', '-c', 'android.intent.category.HOME') -Serial $script:TvSerial).StdOut -split "`r?`n")[-1].Trim()
}

function Set-TvHome([Parameter(Mandatory)][string]$Component, [Parameter(Mandatory)][string]$Reason) {
    if (-not $script:TvSerial) { Initialize-TvChange }
    $orig = Get-TvHome
    if ($orig -eq $Component) { Write-Host "HOME ya es $Component; no se registra."; return }
    $cmd = "cmd package set-home-activity --user 0 $Component"
    $r = Invoke-TvAdb -AdbArgs @('shell', 'cmd', 'package', 'set-home-activity', '--user', '0', $Component) -Serial $script:TvSerial
    $now = Get-TvHome
    $ok = ($r.ExitCode -eq 0) -and ($now -eq $Component)
    $result = if ($ok) { "OK ($orig -> $now)" } else { "FALLO (código $($r.ExitCode), HOME actual $now)" }
    # Sin efecto (p. ej. el launcher del fabricante tiene más prioridad) -> failed-no-effect.
    # Si antes estaba el selector (ResolverActivity), no hay nada que restaurar.
    $status = if ($now -eq $orig) { 'failed-no-effect' }
              elseif ($orig -eq 'android/com.android.internal.app.ResolverActivity') { 'no-revert-needed' }
              else { 'applied' }
    Add-TvLedger 'home' 'HOME' 'HOME' $orig $Component $cmd "cmd package set-home-activity --user 0 $orig" "$($r.StdOut) $($r.StdErr)".Trim() $result $Reason $status
    if (-not $ok) { throw "No se pudo fijar HOME: $($r.StdOut) $($r.StdErr)" }
}

function Set-TvSetting([Parameter(Mandatory)][ValidateSet('global', 'secure', 'system')][string]$Namespace,
                       [Parameter(Mandatory)][string]$Key, [Parameter(Mandatory)][string]$Value,
                       [Parameter(Mandatory)][string]$Reason) {
    if (-not $script:TvSerial) { Initialize-TvChange }
    $orig = (Invoke-TvAdb -AdbArgs @('shell', 'settings', 'get', $Namespace, $Key) -Serial $script:TvSerial).StdOut
    if ($orig -eq $Value) { Write-Host "$Namespace/$Key ya vale $Value; no se registra."; return }
    $cmd = "settings put $Namespace $Key $Value"
    $r = Invoke-TvAdb -AdbArgs @('shell', 'settings', 'put', $Namespace, $Key, $Value) -Serial $script:TvSerial
    $now = (Invoke-TvAdb -AdbArgs @('shell', 'settings', 'get', $Namespace, $Key) -Serial $script:TvSerial).StdOut
    $ok = ($r.ExitCode -eq 0) -and ($now -eq $Value)
    $revert = if ($orig -eq 'null') { "settings delete $Namespace $Key" } else { "settings put $Namespace $Key $orig" }
    $result = if ($ok) { "OK ($orig -> $now)" } else { "FALLO (código $($r.ExitCode), valor actual $now)" }
    Add-TvLedger 'setting' $Namespace $Key $orig $Value $cmd $revert "$($r.StdOut) $($r.StdErr)".Trim() $result $Reason (Get-TvLedgerStatus $orig $now)
    if (-not $ok) { throw "No se pudo cambiar $Namespace/$Key" }
}
