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
  - Launcher (Kind=home): restaura la actividad de inicio original.
  - Permisos (Kind=appops): restaura el modo de operación original de la app.
  - Ignora las filas con Status distinto de 'applied'.
  - No elimina archivos, no desinstala nada y no restablece el televisor.
  - Se detiene ante el primer error. Con -ContinueOnError intenta el resto,
    muestra todos los errores y termina con código 1.
  - Con -WhatIf muestra lo que haría sin ejecutar nada.

  Valores del campo 'Status' en changes.csv:
  - applied: cambio activo que restore.ps1 revertirá.
  - reverted: cambio que ya ha sido revertido con éxito.
  - failed-no-effect: comando ejecutado que no tuvo efecto en el dispositivo (p. ej. set-home-activity con menor prioridad).
  - uninstalled-by-user: paquete que el usuario desinstaló posteriormente de forma manual.
  - reenabled-externally: paquete o ajuste reactivado por el sistema o una acción externa (p. ej. vinculación Bluetooth).
  - no-revert-needed: cambio que no requiere reversión (p. ej. HOME cuando el valor anterior era el selector de actividades ResolverActivity).

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\restore.ps1 -WhatIf   # ejecución más reciente del alias de config.psd1
  powershell -ExecutionPolicy Bypass -File .\restore.ps1 -RunDir runs\mi-tv-20261115 -WhatIf
  powershell -ExecutionPolicy Bypass -File .\restore.ps1 -RunDir runs\mi-tv-20261115
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$Serial = '',
    [string]$ConfigPath = '',
    [string]$RunDir = '',
    [string]$LedgerPath = '',
    [switch]$ContinueOnError,
    [switch]$Force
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
    # Si no hay config.psd1, continuamos si se especificaron LedgerPath o RunDir directamente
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

$logFile = Join-Path (Split-Path -Parent $ledger) 'restore-log.txt'
$failures = New-Object System.Collections.Generic.List[string]

function Write-Log([string]$Message, [string]$Color = 'Gray') {
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    Write-TvUtf8File -Path $logFile -Content ($line + [Environment]::NewLine) -Append -NoBom
    Write-Host $line -ForegroundColor $Color
}

# Sin registro no se sabe qué revertir: es un error, no "nada que hacer".
if (-not (Test-Path $ledger)) { Write-Host "ERROR  No existe $ledger. Indica la ejecución con -RunDir runs\<alias>-<yyyyMMdd> o -LedgerPath." -ForegroundColor Red; exit 1 }
$rows = @(Import-Csv $ledger | Where-Object { $_.Status -eq 'applied' })
if ($rows.Count -eq 0) { Write-Host 'changes.csv no tiene cambios activos. Nada que revertir.'; exit 0 }

# Determinar Serial
$tvSerial = ''
try {
    $tvSerial = Get-TvSerial -Config $config -Serial $Serial
} catch {
    if ($Serial) { $tvSerial = $Serial }
}

$isWhatIf = $WhatIfPreference

Write-Log "=== $(if ($isWhatIf) { 'Simulación (-WhatIf)' } else { 'Restauración' }) iniciada ($($rows.Count) cambio(s) registrados, dispositivo $($tvSerial)) ==="

# Conexión: comprueba si el televisor responde
$deviceOnline = $false
if ($tvSerial) {
    $stateCheck = (Invoke-TvAdbRaw @('-s', $tvSerial, 'get-state')).StdOut
    if ($stateCheck -eq 'device') {
        $deviceOnline = $true
    } elseif (-not $isWhatIf) {
        Invoke-TvAdbRaw @('connect', $tvSerial) | Out-Null
        $stateCheck = (Invoke-TvAdbRaw @('-s', $tvSerial, 'get-state')).StdOut
        if ($stateCheck -eq 'device') {
            $deviceOnline = $true
        }
    }
}

if (-not $deviceOnline) {
    if ($isWhatIf) {
        Write-Log "AVISO: Dispositivo '$tvSerial' no conectado por ADB. Simulando acciones a partir de changes.csv." 'Yellow'
    } else {
        Write-Log "ERROR  El televisor $tvSerial no responde por ADB (estado: '$stateCheck')." 'Red'
        exit 1
    }
}

function Fail([string]$Message) {
    Write-Log "ERROR  $Message" 'Red'
    $failures.Add($Message)
    if (-not $ContinueOnError) {
        Write-Log 'Restauración detenida por error. Corrige el problema y vuelve a ejecutar (es seguro repetirla).' 'Red'
        exit 1
    }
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
                if ($deviceOnline) {
                    $disabled = (Invoke-TvAdb -AdbArgs @('shell', 'pm', 'list', 'packages', '-d') -Serial $tvSerial -ThrowOnError).StdOut -split "`r?`n" |
                        ForEach-Object { $_ -replace '^package:', '' }
                    $installed = (Invoke-TvAdb -AdbArgs @('shell', 'pm', 'list', 'packages') -Serial $tvSerial -ThrowOnError).StdOut -split "`r?`n" |
                        ForEach-Object { $_ -replace '^package:', '' }
                    if ($installed -notcontains $pkg) { Fail "$pkg no aparece instalado; no se puede habilitar."; continue }
                    if ($disabled -notcontains $pkg) { Write-Log "SALTO  $pkg ya está habilitado."; continue }
                }
                if ($PSCmdlet.ShouldProcess($pkg, 'pm enable --user 0')) {
                    $r = Invoke-TvAdb -AdbArgs @('shell', 'pm', 'enable', '--user', '0', $pkg) -Serial $tvSerial -ThrowOnError
                    $still = (Invoke-TvAdb -AdbArgs @('shell', 'pm', 'list', 'packages', '-d') -Serial $tvSerial -ThrowOnError).StdOut -split "`r?`n" |
                        ForEach-Object { $_ -replace '^package:', '' }
                    if ($still -contains $pkg) { Fail "$pkg sigue deshabilitado tras 'pm enable' ($($r.StdOut))." }
                    else { Write-Log "OK     $pkg habilitado ($($r.StdOut))" 'Green' }
                }
            }
            'setting' {
                $ns = $first.Namespace; $key = $first.Target
                $original = $first.OriginalValue; $applied = $last.AppliedValue
                if ($deviceOnline) {
                    $current = (Invoke-TvAdb -AdbArgs @('shell', 'settings', 'get', $ns, $key) -Serial $tvSerial -ThrowOnError).StdOut
                    if ($current -eq $original) { Write-Log "SALTO  $ns/$key ya tiene su valor original ($original)."; continue }
                    if ($current -ne $applied -and -not $Force) {
                        Write-Log "AVISO  $ns/$key vale '$current', no '$applied' (cambiado fuera de este procedimiento). No se toca; usa -Force para restaurar '$original'." 'Yellow'
                        continue
                    }
                }
                if ($PSCmdlet.ShouldProcess("$ns/$key", "restaurar '$original'")) {
                    if ($original -eq 'null') {
                        Invoke-TvAdb -AdbArgs @('shell', 'settings', 'delete', $ns, $key) -Serial $tvSerial -ThrowOnError | Out-Null
                    } else {
                        Invoke-TvAdb -AdbArgs @('shell', 'settings', 'put', $ns, $key, $original) -Serial $tvSerial -ThrowOnError | Out-Null
                    }
                    $now = (Invoke-TvAdb -AdbArgs @('shell', 'settings', 'get', $ns, $key) -Serial $tvSerial -ThrowOnError).StdOut
                    if ($now -ne $original) { Fail "$ns/$key vale '$now' tras restaurar (esperado '$original')." }
                    else { Write-Log "OK     $ns/$key restaurado a '$original'" 'Green' }
                }
            }
            'home' {
                # OriginalValue / AppliedValue = componente HOME (paquete/actividad).
                $original = $first.OriginalValue; $applied = $last.AppliedValue
                if ($deviceOnline) {
                    $current = ((Invoke-TvAdb -AdbArgs @('shell', 'cmd', 'package', 'resolve-activity', '--brief', '-a', 'android.intent.action.MAIN', '-c', 'android.intent.category.HOME') -Serial $tvSerial -ThrowOnError).StdOut -split "`r?`n")[-1].Trim()
                    if ($current -eq $original) { Write-Log "SALTO  HOME ya es '$original'."; continue }
                    if ($current -ne $applied -and -not $Force) {
                        Write-Log "AVISO  HOME es '$current', no '$applied' (cambiado fuera de este procedimiento). No se toca; usa -Force." 'Yellow'
                        continue
                    }
                }
                if ($PSCmdlet.ShouldProcess('HOME', "set-home-activity $original")) {
                    Invoke-TvAdb -AdbArgs @('shell', 'cmd', 'package', 'set-home-activity', '--user', '0', $original) -Serial $tvSerial -ThrowOnError | Out-Null
                    $now = ((Invoke-TvAdb -AdbArgs @('shell', 'cmd', 'package', 'resolve-activity', '--brief', '-a', 'android.intent.action.MAIN', '-c', 'android.intent.category.HOME') -Serial $tvSerial -ThrowOnError).StdOut -split "`r?`n")[-1].Trim()
                    if ($now -ne $original) { Fail "HOME es '$now' tras restaurar (esperado '$original')." }
                    else { Write-Log "OK     HOME restaurado a '$original'" 'Green' }
                }
            }
            'appops' {
                # Namespace = operación (p. ej. RUN_ANY_IN_BACKGROUND); OriginalValue 'default' = sin valor propio.
                $op = $first.Namespace; $pkg = $first.Target
                $original = $first.OriginalValue; $applied = $last.AppliedValue
                if ($deviceOnline) {
                    $raw = (Invoke-TvAdb -AdbArgs @('shell', 'cmd', 'appops', 'get', $pkg, $op) -Serial $tvSerial -ThrowOnError).StdOut
                    $current = if ($raw -match "${op}:\s*(\w+)") { $matches[1] } else { 'default' }
                    if ($current -eq $original) { Write-Log "SALTO  appops $pkg $op ya vale '$original'."; continue }
                    if ($current -ne $applied -and -not $Force) {
                        Write-Log "AVISO  appops $pkg $op vale '$current', no '$applied' (cambiado fuera de este procedimiento). No se toca; usa -Force." 'Yellow'
                        continue
                    }
                }
                if ($PSCmdlet.ShouldProcess("$pkg $op", "appops set $original")) {
                    Invoke-TvAdb -AdbArgs @('shell', 'cmd', 'appops', 'set', $pkg, $op, $original) -Serial $tvSerial -ThrowOnError | Out-Null
                    $raw = (Invoke-TvAdb -AdbArgs @('shell', 'cmd', 'appops', 'get', $pkg, $op) -Serial $tvSerial -ThrowOnError).StdOut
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
    Write-Log "=== $(if ($isWhatIf) { 'Simulación' } else { 'Restauración' }) terminada con $($failures.Count) error(es): ===" 'Red'
    $failures | ForEach-Object { Write-Log "  - $_" 'Red' }
    exit 1
}

if ($isWhatIf) {
    Write-Log '=== Simulación (-WhatIf) terminada sin errores. ===' 'Green'
} else {
    Write-Log '=== Restauración terminada sin errores. Reinicia el televisor si un cambio de launcher lo requiere. ===' 'Green'
}
