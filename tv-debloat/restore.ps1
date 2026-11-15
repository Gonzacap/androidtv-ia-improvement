<#
.SYNOPSIS
  Revierte SOLO los cambios registrados en changes.csv por este procedimiento.
.DESCRIPTION
  - Paquetes (Kind=package): los vuelve a habilitar con 'pm enable --user 0'
    si siguen deshabilitados. Si ya están habilitados, no hace nada.
  - Ajustes (Kind=setting): restaura el valor original (o lo borra si el
    original era 'null', es decir, no definido) SOLO si el valor actual sigue
    siendo el que aplicó este procedimiento. Si alguien lo cambió después, lo
    deja como está y avisa (usa -Force para restaurarlo igualmente).
  - Ignora las filas con Status distinto de 'applied' (p. ej. 'reverted').
  - No elimina archivos, no desinstala nada y no restablece el televisor.
  - Se detiene ante el primer error. Con -ContinueOnError intenta el resto,
    muestra todos los errores y termina con código 1.
  - Con -WhatIf muestra lo que haría sin ejecutar nada.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\restore.ps1 -WhatIf
  powershell -ExecutionPolicy Bypass -File .\restore.ps1
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$Serial = '{{YOUR_TV_IP}}:{{PUERTO_TV}}',
    [string]$LedgerPath = '',   # por defecto, changes.csv junto a este script
    [switch]$ContinueOnError,
    [switch]$Force
)
$ErrorActionPreference = 'Stop'

$ledger = if ($LedgerPath) { $LedgerPath } else { Join-Path $PSScriptRoot 'changes.csv' }
$logFile = Join-Path (Split-Path -Parent $ledger) 'restore-log.txt'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$failures = New-Object System.Collections.Generic.List[string]

function Write-Log([string]$Message, [string]$Color = 'Gray') {
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    [IO.File]::AppendAllText($logFile, $line + [Environment]::NewLine, $utf8)
    Write-Host $line -ForegroundColor $Color
}

function Invoke-AdbRaw([string[]]$AdbArgs) {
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
    [pscustomobject]@{ ExitCode = $p.ExitCode; StdOut = $out.Result.Trim(); StdErr = $err.Result.Trim() }
}

function Invoke-Adb([string[]]$AdbArgs) {
    $r = Invoke-AdbRaw (@('-s', $Serial) + $AdbArgs)
    if ($r.ExitCode -ne 0 -or $r.StdErr -or $r.StdOut -match '^(Error|Exception)|Exception:') {
        throw "adb $($AdbArgs -join ' ') falló (código $($r.ExitCode)): $($r.StdOut) $($r.StdErr)"
    }
    $r
}

function Fail([string]$Message) {
    Write-Log "ERROR  $Message" 'Red'
    $failures.Add($Message)
    if (-not $ContinueOnError) {
        Write-Log 'Restauración detenida por error. Corrige el problema y vuelve a ejecutar (es seguro repetirla).' 'Red'
        exit 1
    }
}

if (-not (Test-Path $ledger)) { Write-Host "No existe $ledger. No hay cambios que revertir."; exit 0 }
$rows = @(Import-Csv $ledger | Where-Object { $_.Status -eq 'applied' })
if ($rows.Count -eq 0) { Write-Host 'changes.csv no tiene cambios activos. Nada que revertir.'; exit 0 }

Write-Log "=== Restauración iniciada ($($rows.Count) cambio(s) registrados, dispositivo $Serial) ==="

# Conexión: intenta reconectar una vez si hace falta.
$state = (Invoke-AdbRaw @('-s', $Serial, 'get-state')).StdOut
if ($state -ne 'device') {
    Invoke-AdbRaw @('connect', $Serial) | Out-Null
    $state = (Invoke-AdbRaw @('-s', $Serial, 'get-state')).StdOut
    if ($state -ne 'device') { Write-Log "ERROR  El televisor $Serial no responde por ADB (estado: '$state')." 'Red'; exit 1 }
}

# Si un mismo elemento se cambió varias veces: valor original = el de la primera fila,
# valor aplicado = el de la última. Se procesa en orden inverso al de aplicación.
$groups = $rows | Group-Object Kind, Namespace, Target |
    Sort-Object { [int]($_.Group | Select-Object -Last 1).Id } -Descending

foreach ($g in $groups) {
    $first = $g.Group | Select-Object -First 1
    $last = $g.Group | Select-Object -Last 1
    try {
        switch ($first.Kind) {
            'package' {
                $pkg = $first.Target
                $disabled = (Invoke-Adb @('shell', 'pm', 'list', 'packages', '-d')).StdOut -split "`r?`n" |
                    ForEach-Object { $_ -replace '^package:', '' }
                $installed = (Invoke-Adb @('shell', 'pm', 'list', 'packages')).StdOut -split "`r?`n" |
                    ForEach-Object { $_ -replace '^package:', '' }
                if ($installed -notcontains $pkg) { Fail "$pkg no aparece instalado; no se puede habilitar."; continue }
                if ($disabled -notcontains $pkg) { Write-Log "SALTO  $pkg ya está habilitado."; continue }
                if ($PSCmdlet.ShouldProcess($pkg, 'pm enable --user 0')) {
                    $r = Invoke-Adb @('shell', 'pm', 'enable', '--user', '0', $pkg)
                    $still = (Invoke-Adb @('shell', 'pm', 'list', 'packages', '-d')).StdOut -split "`r?`n" |
                        ForEach-Object { $_ -replace '^package:', '' }
                    if ($still -contains $pkg) { Fail "$pkg sigue deshabilitado tras 'pm enable' ($($r.StdOut))." }
                    else { Write-Log "OK     $pkg habilitado ($($r.StdOut))" 'Green' }
                }
            }
            'setting' {
                $ns = $first.Namespace; $key = $first.Target
                $original = $first.OriginalValue; $applied = $last.AppliedValue
                $current = (Invoke-Adb @('shell', 'settings', 'get', $ns, $key)).StdOut
                if ($current -eq $original) { Write-Log "SALTO  $ns/$key ya tiene su valor original ($original)."; continue }
                if ($current -ne $applied -and -not $Force) {
                    Write-Log "AVISO  $ns/$key vale '$current', no '$applied' (cambiado fuera de este procedimiento). No se toca; usa -Force para restaurar '$original'." 'Yellow'
                    continue
                }
                if ($PSCmdlet.ShouldProcess("$ns/$key", "restaurar '$original'")) {
                    if ($original -eq 'null') { Invoke-Adb @('shell', 'settings', 'delete', $ns, $key) | Out-Null }
                    else { Invoke-Adb @('shell', 'settings', 'put', $ns, $key, $original) | Out-Null }
                    $now = (Invoke-Adb @('shell', 'settings', 'get', $ns, $key)).StdOut
                    if ($now -ne $original) { Fail "$ns/$key vale '$now' tras restaurar (esperado '$original')." }
                    else { Write-Log "OK     $ns/$key restaurado a '$original'" 'Green' }
                }
            }
            'home' {
                # OriginalValue / AppliedValue = componente HOME (paquete/actividad).
                $original = $first.OriginalValue; $applied = $last.AppliedValue
                $current = ((Invoke-Adb @('shell', 'cmd', 'package', 'resolve-activity', '--brief', '-a', 'android.intent.action.MAIN', '-c', 'android.intent.category.HOME')).StdOut -split "`r?`n")[-1].Trim()
                if ($current -eq $original) { Write-Log "SALTO  HOME ya es '$original'."; continue }
                if ($current -ne $applied -and -not $Force) {
                    Write-Log "AVISO  HOME es '$current', no '$applied' (cambiado fuera de este procedimiento). No se toca; usa -Force." 'Yellow'
                    continue
                }
                if ($PSCmdlet.ShouldProcess('HOME', "set-home-activity $original")) {
                    Invoke-Adb @('shell', 'cmd', 'package', 'set-home-activity', '--user', '0', $original) | Out-Null
                    $now = ((Invoke-Adb @('shell', 'cmd', 'package', 'resolve-activity', '--brief', '-a', 'android.intent.action.MAIN', '-c', 'android.intent.category.HOME')).StdOut -split "`r?`n")[-1].Trim()
                    if ($now -ne $original) { Fail "HOME es '$now' tras restaurar (esperado '$original')." }
                    else { Write-Log "OK     HOME restaurado a '$original'" 'Green' }
                }
            }
            'appops' {
                # Namespace = operación (p. ej. RUN_ANY_IN_BACKGROUND); OriginalValue 'default' = sin valor propio.
                $op = $first.Namespace; $pkg = $first.Target
                $original = $first.OriginalValue; $applied = $last.AppliedValue
                $raw = (Invoke-Adb @('shell', 'cmd', 'appops', 'get', $pkg, $op)).StdOut
                $current = if ($raw -match "${op}:\s*(\w+)") { $matches[1] } else { 'default' }
                if ($current -eq $original) { Write-Log "SALTO  appops $pkg $op ya vale '$original'."; continue }
                if ($current -ne $applied -and -not $Force) {
                    Write-Log "AVISO  appops $pkg $op vale '$current', no '$applied' (cambiado fuera de este procedimiento). No se toca; usa -Force." 'Yellow'
                    continue
                }
                if ($PSCmdlet.ShouldProcess("$pkg $op", "appops set $original")) {
                    Invoke-Adb @('shell', 'cmd', 'appops', 'set', $pkg, $op, $original) | Out-Null
                    $raw = (Invoke-Adb @('shell', 'cmd', 'appops', 'get', $pkg, $op)).StdOut
                    $now = if ($raw -match "${op}:\s*(\w+)") { $matches[1] } else { 'default' }
                    if ($now -ne $original) { Fail "appops $pkg $op vale '$now' tras restaurar (esperado '$original')." }
                    else { Write-Log "OK     appops $pkg $op restaurado a '$original'" 'Green' }
                }
            }
            default { Fail "Tipo de cambio desconocido en fila Id=$($first.Id): '$($first.Kind)'." }
        }
    } catch {
        Fail $_.Exception.Message
    }
}

if ($failures.Count -gt 0) {
    Write-Log "=== Restauración terminada con $($failures.Count) error(es): ===" 'Red'
    $failures | ForEach-Object { Write-Log "  - $_" 'Red' }
    exit 1
}
Write-Log '=== Restauración terminada sin errores. Reinicia el televisor si un cambio de launcher lo requiere. ===' 'Green'
