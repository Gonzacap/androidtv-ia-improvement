<#
.SYNOPSIS
  Funciones para aplicar UN cambio reversible al televisor y registrarlo de inmediato.
.DESCRIPTION
  Uso (dot-source):  . .\tvchange.ps1
    Disable-TvPackage com.ejemplo.paquete -Reason 'motivo'
    Set-TvSetting global window_animation_scale 0.5 -Reason 'motivo'
  Cada cambio se anota en changes.csv (lo lee restore.ps1), disabled.txt y DEBLOAT-LOG.md.
  Solo usa 'pm disable-user --user 0' y 'settings put'. Nunca desinstala.
#>
$script:TvSerial = '{{YOUR_TV_IP}}:{{PUERTO_TV}}'
$script:TvDir = $PSScriptRoot
$script:Utf8 = New-Object System.Text.UTF8Encoding($false)

function Invoke-TvAdb([string[]]$AdbArgs) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'adb'
    $psi.Arguments = (@('-s', $script:TvSerial) + $AdbArgs | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' '
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = $script:Utf8
    $psi.StandardErrorEncoding = $script:Utf8
    $p = [Diagnostics.Process]::Start($psi)
    $out = $p.StandardOutput.ReadToEndAsync()
    $err = $p.StandardError.ReadToEndAsync()
    $p.WaitForExit()
    [pscustomobject]@{ ExitCode = $p.ExitCode; StdOut = $out.Result.Trim(); StdErr = $err.Result.Trim() }
}

function Add-TvLedger($Kind, $Namespace, $Target, $Original, $Applied, $Command, $Revert, $Output, $Result, $Reason) {
    $csv = Join-Path $script:TvDir 'changes.csv'
    $ids = @(Import-Csv $csv | ForEach-Object { [int]$_.Id })
    $id = if ($ids.Count) { ($ids | Measure-Object -Maximum).Maximum + 1 } else { 1 }
    $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $row = [pscustomobject]@{ Id = $id; Timestamp = $ts; Kind = $Kind; Namespace = $Namespace; Target = $Target
        OriginalValue = $Original; AppliedValue = $Applied; Command = $Command; RevertCommand = $Revert; Status = 'applied' }
    $line = ($row | ConvertTo-Csv -NoTypeInformation | Select-Object -Skip 1)
    [IO.File]::AppendAllText($csv, $line + "`r`n", $script:Utf8)
    $md = "| $id | $ts | ``$Target`` | ``$Command`` | $($Output -replace '\|','/' -replace "`r?`n",' ') | $Result | ``$Revert`` |"
    [IO.File]::AppendAllText((Join-Path $script:TvDir 'DEBLOAT-LOG.md'), $md + "`r`n", $script:Utf8)
    Write-Host "Registrado #$id $Target ($Reason): $Result"
}

function Get-TvDisabled { ((Invoke-TvAdb @('shell', 'pm', 'list', 'packages', '-d')).StdOut -split "`r?`n") -replace '^package:', '' }

function Disable-TvPackage([Parameter(Mandatory)][string]$Package, [Parameter(Mandatory)][string]$Reason) {
    $installed = ((Invoke-TvAdb @('shell', 'pm', 'list', 'packages')).StdOut -split "`r?`n") -replace '^package:', ''
    if ($installed -notcontains $Package) { throw "$Package no está instalado; no se toca." }
    if ((Get-TvDisabled) -contains $Package) { Write-Host "$Package ya estaba deshabilitado; no se registra."; return }
    $cmd = "pm disable-user --user 0 $Package"
    $r = Invoke-TvAdb @('shell', 'pm', 'disable-user', '--user', '0', $Package)
    $ok = ($r.ExitCode -eq 0) -and ((Get-TvDisabled) -contains $Package)
    $result = if ($ok) { 'OK (verificado en pm list packages -d)' } else { "FALLO (código $($r.ExitCode))" }
    Add-TvLedger 'package' '' $Package 'enabled' 'disabled-user' $cmd "pm enable --user 0 $Package" "$($r.StdOut) $($r.StdErr)".Trim() $result $Reason
    if ($ok) { [IO.File]::AppendAllText((Join-Path $script:TvDir 'disabled.txt'), "$Package`r`n", $script:Utf8) }
    else { throw "No se pudo deshabilitar $Package : $($r.StdOut) $($r.StdErr)" }
}

function Get-TvAppOp([string]$Package, [string]$Op) {
    $raw = (Invoke-TvAdb @('shell', 'cmd', 'appops', 'get', $Package, $Op)).StdOut
    if ($raw -match "${Op}:\s*(\w+)") { $matches[1] } else { 'default' }
}

function Set-TvAppOp([Parameter(Mandatory)][string]$Package, [Parameter(Mandatory)][string]$Op,
                     [Parameter(Mandatory)][ValidateSet('ignore', 'deny', 'allow', 'default')][string]$Mode,
                     [Parameter(Mandatory)][string]$Reason) {
    $orig = Get-TvAppOp $Package $Op
    if ($orig -eq $Mode) { Write-Host "appops $Package $Op ya vale $Mode; no se registra."; return }
    $cmd = "cmd appops set $Package $Op $Mode"
    $r = Invoke-TvAdb @('shell', 'cmd', 'appops', 'set', $Package, $Op, $Mode)
    $now = Get-TvAppOp $Package $Op
    $ok = ($r.ExitCode -eq 0) -and ($now -eq $Mode)
    $result = if ($ok) { "OK ($orig -> $now)" } else { "FALLO (código $($r.ExitCode), valor actual $now)" }
    Add-TvLedger 'appops' $Op $Package $orig $Mode $cmd "cmd appops set $Package $Op $orig" "$($r.StdOut) $($r.StdErr)".Trim() $result $Reason
    if (-not $ok) { throw "No se pudo cambiar appops $Package $Op" }
}

function Get-TvHome {
    ((Invoke-TvAdb @('shell', 'cmd', 'package', 'resolve-activity', '--brief', '-a', 'android.intent.action.MAIN', '-c', 'android.intent.category.HOME')).StdOut -split "`r?`n")[-1].Trim()
}

function Set-TvHome([Parameter(Mandatory)][string]$Component, [Parameter(Mandatory)][string]$Reason) {
    $orig = Get-TvHome
    if ($orig -eq $Component) { Write-Host "HOME ya es $Component; no se registra."; return }
    $cmd = "cmd package set-home-activity --user 0 $Component"
    $r = Invoke-TvAdb @('shell', 'cmd', 'package', 'set-home-activity', '--user', '0', $Component)
    $now = Get-TvHome
    $ok = ($r.ExitCode -eq 0) -and ($now -eq $Component)
    $result = if ($ok) { "OK ($orig -> $now)" } else { "FALLO (código $($r.ExitCode), HOME actual $now)" }
    Add-TvLedger 'home' 'HOME' 'HOME' $orig $Component $cmd "cmd package set-home-activity --user 0 $orig" "$($r.StdOut) $($r.StdErr)".Trim() $result $Reason
    if (-not $ok) { throw "No se pudo fijar HOME: $($r.StdOut) $($r.StdErr)" }
}

function Set-TvSetting([Parameter(Mandatory)][ValidateSet('global', 'secure', 'system')][string]$Namespace,
                       [Parameter(Mandatory)][string]$Key, [Parameter(Mandatory)][string]$Value,
                       [Parameter(Mandatory)][string]$Reason) {
    $orig = (Invoke-TvAdb @('shell', 'settings', 'get', $Namespace, $Key)).StdOut
    if ($orig -eq $Value) { Write-Host "$Namespace/$Key ya vale $Value; no se registra."; return }
    $cmd = "settings put $Namespace $Key $Value"
    $r = Invoke-TvAdb @('shell', 'settings', 'put', $Namespace, $Key, $Value)
    $now = (Invoke-TvAdb @('shell', 'settings', 'get', $Namespace, $Key)).StdOut
    $ok = ($r.ExitCode -eq 0) -and ($now -eq $Value)
    $revert = if ($orig -eq 'null') { "settings delete $Namespace $Key" } else { "settings put $Namespace $Key $orig" }
    $result = if ($ok) { "OK ($orig -> $now)" } else { "FALLO (código $($r.ExitCode), valor actual $now)" }
    Add-TvLedger 'setting' $Namespace $Key $orig $Value $cmd $revert "$($r.StdOut) $($r.StdErr)".Trim() $result $Reason
    if (-not $ok) { throw "No se pudo cambiar $Namespace/$Key" }
}
