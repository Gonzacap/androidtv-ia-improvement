<#
.SYNOPSIS
  Comprobación de SOLO LECTURA del estado actual frente a changes.csv.
.DESCRIPTION
  Compara cada cambio activo (Status=applied) registrado en changes.csv con el
  estado real del televisor para detectar discrepancias o reactivaciones externas
  (por ejemplo, tras vincular un mando Bluetooth o una actualización del sistema):
  - Paquetes: deshabilitado, habilitado (reactivado externamente) o desinstalado por el usuario.
  - Ajustes (global/secure/system): valor actual frente al valor aplicado.
  - AppOps: modo actual frente al valor aplicado.
  - Launcher HOME: actividad de inicio actual frente a la aplicada.

  No modifica el televisor ni changes.csv. Si detecta diferencias, propone los cambios
  correspondientes para mantener el registro sincronizado.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\status.ps1
  powershell -ExecutionPolicy Bypass -File .\status.ps1 -RunDir runs\mi-tv-20261115
#>
[CmdletBinding()]
param(
    [string]$Serial = '',
    [string]$ConfigPath = '',
    [string]$RunDir = '',
    [string]$LedgerPath = ''
)
$ErrorActionPreference = 'Stop'

$commonPath = Join-Path $PSScriptRoot 'lib\common.ps1'
if (-not (Test-Path $commonPath)) {
    $commonPath = Join-Path (Get-Location) 'tv-debloat\lib\common.ps1'
}
. $commonPath

$config = $null
try {
    $config = Get-TvConfig -ConfigPath $ConfigPath -RunDir $RunDir
} catch {
    # Continuar si se especifican LedgerPath o RunDir directamente
}

$runDirResolved = ''
if (-not $LedgerPath) {
    try {
        $runDirResolved = Get-RunDir -Config $config -RunDir $RunDir -ConfigPath $ConfigPath
    } catch {
        Write-Host "ERROR  $($_.Exception.Message)" -ForegroundColor Red
        exit 1
    }
    # Sin config.psd1 en la raíz, usa la copia guardada en la carpeta de ejecución.
    if (-not $config) { try { $config = Get-TvConfig -RunDir $runDirResolved } catch { } }
}

$ledger = if ($LedgerPath) {
    if ([IO.Path]::IsPathRooted($LedgerPath)) { $LedgerPath } else { (Join-Path (Get-Location) $LedgerPath) }
} else {
    Join-Path $runDirResolved 'changes.csv'
}

if (-not (Test-Path $ledger)) {
    Write-Host "ERROR  No existe $ledger. Indica la ejecución con -RunDir runs\<alias>-<yyyyMMdd> o -LedgerPath." -ForegroundColor Red
    exit 1
}

$rows = @(Import-Csv $ledger | Where-Object { $_.Status -eq 'applied' })
if ($rows.Count -eq 0) {
    Write-Host "changes.csv no tiene filas con Status='applied'. Nada que comprobar."
    exit 0
}

$tvSerial = ''
try {
    $tvSerial = Get-TvSerial -Config $config -Serial $Serial
} catch {
    if ($Serial) { $tvSerial = $Serial }
}

if (-not $tvSerial) {
    Write-Host "ERROR  No se pudo determinar el televisor. Indica -Serial <ip:puerto> o usa una ejecución con config.psd1." -ForegroundColor Red
    exit 1
}
$stateCheck = (Invoke-TvAdbRaw @('-s', $tvSerial, 'get-state')).StdOut
if ($stateCheck -ne 'device') {
    Write-Host "ERROR  El televisor '$tvSerial' no responde por ADB (estado: '$stateCheck'). Conéctalo e intenta de nuevo." -ForegroundColor Red
    exit 1
}

Write-Host "=== Comparando estado del televisor ($tvSerial) con $ledger ===" -ForegroundColor Cyan
Write-Host "Total cambios 'applied': $($rows.Count)`n"

# Obtener listas completas para optimizar consultas
$installedPackages = ((Invoke-TvAdb -AdbArgs @('shell', 'pm', 'list', 'packages') -Serial $tvSerial).StdOut -split "`r?`n") -replace '^package:', ''
$disabledPackages = ((Invoke-TvAdb -AdbArgs @('shell', 'pm', 'list', 'packages', '-d') -Serial $tvSerial).StdOut -split "`r?`n") -replace '^package:', ''
$currentHome = ((Invoke-TvAdb -AdbArgs @('shell', 'cmd', 'package', 'resolve-activity', '--brief', '-a', 'android.intent.action.MAIN', '-c', 'android.intent.category.HOME') -Serial $tvSerial).StdOut -split "`r?`n")[-1].Trim()

$discrepancies = New-Object System.Collections.Generic.List[pscustomobject]

foreach ($row in $rows) {
    $id = $row.Id
    $kind = $row.Kind
    $target = $row.Target
    $applied = $row.AppliedValue

    switch ($kind) {
        'package' {
            if ($installedPackages -notcontains $target) {
                $discrepancies.Add([pscustomobject]@{
                    Id              = $id
                    Tipo            = 'package'
                    Elemento        = $target
                    Esperado        = 'disabled-user'
                    Actual          = 'no instalado'
                    EstadoPropuesto = 'uninstalled-by-user'
                    Detalle         = 'El paquete fue desinstalado (probablemente por el usuario)'
                })
            } elseif ($disabledPackages -notcontains $target) {
                $discrepancies.Add([pscustomobject]@{
                    Id              = $id
                    Tipo            = 'package'
                    Elemento        = $target
                    Esperado        = 'disabled-user'
                    Actual          = 'habilitado'
                    EstadoPropuesto = 'reenabled-externally'
                    Detalle         = 'El paquete fue reactivado (sistema o evento externo)'
                })
            }
        }
        'setting' {
            $ns = $row.Namespace
            $curVal = (Invoke-TvAdb -AdbArgs @('shell', 'settings', 'get', $ns, $target) -Serial $tvSerial).StdOut.Trim()
            if ($curVal -ne $applied) {
                $discrepancies.Add([pscustomobject]@{
                    Id              = $id
                    Tipo            = "setting ($ns)"
                    Elemento        = $target
                    Esperado        = $applied
                    Actual          = $curVal
                    EstadoPropuesto = 'reenabled-externally'
                    Detalle         = "El ajuste cambió de '$applied' a '$curVal'"
                })
            }
        }
        'appops' {
            $op = $row.Namespace
            $raw = (Invoke-TvAdb -AdbArgs @('shell', 'cmd', 'appops', 'get', $target, $op) -Serial $tvSerial).StdOut
            $curMode = if ($raw -match "${op}:\s*(\w+)") { $matches[1] } else { 'default' }
            if ($curMode -ne $applied) {
                $discrepancies.Add([pscustomobject]@{
                    Id              = $id
                    Tipo            = "appops ($op)"
                    Elemento        = $target
                    Esperado        = $applied
                    Actual          = $curMode
                    EstadoPropuesto = 'reenabled-externally'
                    Detalle         = "El modo appops cambió de '$applied' a '$curMode'"
                })
            }
        }
        'home' {
            if ($currentHome -ne $applied) {
                $discrepancies.Add([pscustomobject]@{
                    Id              = $id
                    Tipo            = 'home'
                    Elemento        = 'HOME'
                    Esperado        = $applied
                    Actual          = $currentHome
                    EstadoPropuesto = 'reenabled-externally'
                    Detalle         = "HOME resuelve a '$currentHome' en vez de '$applied'"
                })
            }
        }
    }
}

if ($discrepancies.Count -eq 0) {
    Write-Host "OK: Todos los $($rows.Count) cambios 'applied' coinciden con el estado actual del televisor." -ForegroundColor Green
} else {
    Write-Host "AVISO: Se encontraron $($discrepancies.Count) diferencia(s) entre el registro y el televisor:`n" -ForegroundColor Yellow
    $discrepancies | Format-Table -AutoSize | Out-String | Write-Host

    Write-Host "`nPropuesta de actualización de Status en changes.csv:" -ForegroundColor Cyan
    foreach ($d in $discrepancies) {
        Write-Host "  Fila #$($d.Id) ($($d.Elemento)): Status 'applied' -> '$($d.EstadoPropuesto)' ($($d.Detalle))"
    }
    Write-Host "`nPara aplicar estos cambios en changes.csv, edita el archivo manualmente o confirma con el usuario." -ForegroundColor Gray
}
