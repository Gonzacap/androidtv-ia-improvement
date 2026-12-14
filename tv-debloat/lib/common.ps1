<#
.SYNOPSIS
  Funciones comunes para los scripts de debloat de Android TV.
.DESCRIPTION
  Proporciona utilidades compartidas:
  - Carga y resolución de configuración (Get-TvConfig)
  - Resolución y creación de carpetas de ejecución (Get-RunDir)
  - Resolución del identificador del televisor (Get-TvSerial)
  - Ejecución estandarizada de comandos ADB (Invoke-TvAdb, Invoke-TvAdbRaw)
  - Escritura de archivos en UTF-8 con o sin BOM (Write-TvUtf8File)
#>

$script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$script:Utf8Bom   = New-Object System.Text.UTF8Encoding($true)

function Write-TvUtf8File {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Content,
        [switch]$Append,
        [switch]$NoBom
    )
    $encoding = if ($NoBom) { $script:Utf8NoBom } else { $script:Utf8Bom }
    $parent = Split-Path -Parent $Path
    if ($parent -and -not (Test-Path $parent)) {
        New-Item -ItemType Directory -Force $parent | Out-Null
    }
    if ($Append) {
        [IO.File]::AppendAllText($Path, $Content, $encoding)
    } else {
        [IO.File]::WriteAllText($Path, $Content, $encoding)
    }
}

function Get-TvConfig {
    [CmdletBinding()]
    param(
        [string]$ConfigPath = '',
        [string]$RunDir = ''
    )

    $candidates = @()
    if ($ConfigPath) {
        $candidates += if ([IO.Path]::IsPathRooted($ConfigPath)) { $ConfigPath } else { (Join-Path (Get-Location) $ConfigPath) }
    }
    if ($RunDir) {
        $resolvedRun = if ([IO.Path]::IsPathRooted($RunDir)) { $RunDir } else { (Join-Path (Get-Location) $RunDir) }
        $candidates += (Join-Path $resolvedRun 'config.psd1')
    }

    $repoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    $candidates += (Join-Path (Get-Location) 'config.psd1')
    $candidates += (Join-Path (Get-Location) '..\config.psd1')
    $candidates += (Join-Path $repoRoot 'config.psd1')
    $candidates += (Join-Path (Split-Path $PSScriptRoot -Parent) 'config.psd1')

    foreach ($c in $candidates) {
        if ($c -and (Test-Path $c)) {
            $cfg = Import-PowerShellDataFile -Path $c
            $cfg['_ConfigLoadedFrom'] = (Resolve-Path $c).Path
            return $cfg
        }
    }

    throw 'No se encontró config.psd1. Copia config.example.psd1 a config.psd1 o pasa -ConfigPath.'
}

function Get-RunDir {
    <#
      Sin -RunDir: usa la ejecución más reciente de runs\<alias>-<yyyyMMdd> (una ejecución
      puede durar varios días). Con -New (audit -Stage before) o si no hay ninguna, usa
      runs\<alias>-<fecha de hoy>. Si no hay config, busca la más reciente de cualquier alias
      solo cuando existe una única ejecución; si hay varias, exige -RunDir.
    #>
    [CmdletBinding()]
    param(
        [hashtable]$Config,
        [string]$RunDir = '',
        [string]$ConfigPath = '',
        [switch]$CreateDirectory,
        [switch]$New
    )

    $repoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    $runsRoot = Join-Path $repoRoot 'runs'
    $targetDir = ''

    if ($RunDir) {
        $targetDir = if ([IO.Path]::IsPathRooted($RunDir)) { $RunDir } else { (Join-Path (Get-Location) $RunDir) }
    } else {
        if (-not $Config) {
            try { $Config = Get-TvConfig -ConfigPath $ConfigPath } catch { $Config = $null }
        }
        $existing = @()
        if (Test-Path $runsRoot) {
            $existing = @(Get-ChildItem $runsRoot -Directory | Where-Object { $_.Name -match '^(.+)-(\d{8})$' })
        }
        if ($Config -and $Config.Alias) {
            $alias = $Config.Alias
            $mine = @($existing | Where-Object { $_.Name -match ('^' + [regex]::Escape($alias) + '-\d{8}$') } | Sort-Object Name)
            if ($mine.Count -gt 0 -and -not $New) {
                $targetDir = $mine[-1].FullName
            } else {
                $targetDir = Join-Path $runsRoot ("$alias-" + (Get-Date -Format 'yyyyMMdd'))
            }
        } elseif ($existing.Count -eq 1 -and -not $New) {
            $targetDir = $existing[0].FullName
        } else {
            $names = if ($existing.Count) { ($existing.Name -join ', ') } else { '(ninguna)' }
            throw "No se pudo determinar la carpeta de ejecución: falta config.psd1 con Alias y hay $($existing.Count) ejecución(es) en runs\: $names. Indica -RunDir."
        }
        Write-Host "Carpeta de ejecución: $targetDir" -ForegroundColor DarkGray
    }

    if ($CreateDirectory -and -not (Test-Path $targetDir)) {
        New-Item -ItemType Directory -Force $targetDir | Out-Null
        $destConfig = Join-Path $targetDir 'config.psd1'
        if (-not (Test-Path $destConfig) -and $Config -and $Config['_ConfigLoadedFrom'] -and (Test-Path $Config['_ConfigLoadedFrom'])) {
            Copy-Item $Config['_ConfigLoadedFrom'] $destConfig -Force
        }
    }

    $resolvedPath = Resolve-Path $targetDir -ErrorAction SilentlyContinue
    if ($resolvedPath) { return $resolvedPath.Path } else { return $targetDir }
}

function Protect-TvDir {
    <#
      Restringe una carpeta al usuario actual y SYSTEM. Los archivos (actuales y futuros)
      heredan de ella. No usar /T con (OI)(CI) en archivos: deja su lista de permisos vacía.
      Devuelve $true si icacls terminó bien.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    $me = "$env:USERDOMAIN\$env:USERNAME"
    & icacls $Path /inheritance:r /grant:r "${me}:(OI)(CI)F" /grant:r "*S-1-5-18:(OI)(CI)F" /Q | Out-Null
    if ($LASTEXITCODE -ne 0) { return $false }
    if (Get-ChildItem $Path -Force | Select-Object -First 1) {
        & icacls (Join-Path $Path '*') /reset /T /Q | Out-Null
        if ($LASTEXITCODE -ne 0) { return $false }
    }
    return $true
}

function Get-TvSerial {
    [CmdletBinding()]
    param(
        [hashtable]$Config,
        [string]$Serial = ''
    )
    if ($Serial) { return $Serial }
    if ($Config -and $Config.Ip) {
        $port = if ($Config.Port) { $Config.Port } else { 5555 }
        return "$($Config.Ip):$port"
    }
    throw 'No se pudo determinar la IP del televisor. Especifica -Serial o configura Ip y Port en config.psd1.'
}

function Invoke-TvAdb {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string[]]$AdbArgs,
        [string]$Serial = '',
        [switch]$Raw,
        [switch]$ThrowOnError,
        [switch]$NoTrim
    )

    $fullArgs = if ($Raw -or [string]::IsNullOrEmpty($Serial)) {
        $AdbArgs
    } else {
        @('-s', $Serial) + $AdbArgs
    }

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'adb'
    $psi.Arguments = ($fullArgs | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' '
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = $script:Utf8NoBom
    $psi.StandardErrorEncoding = $script:Utf8NoBom

    $p = [Diagnostics.Process]::Start($psi)
    $outTask = $p.StandardOutput.ReadToEndAsync()
    $errTask = $p.StandardError.ReadToEndAsync()
    $p.WaitForExit()

    $stdout = if ($NoTrim) { $outTask.Result } else { $outTask.Result.Trim() }
    $stderr = if ($NoTrim) { $errTask.Result } else { $errTask.Result.Trim() }

    if ($ThrowOnError -and ($p.ExitCode -ne 0 -or $stderr -or $stdout -match '^(Error|Exception)|Exception:')) {
        throw "adb $($fullArgs -join ' ') falló (código $($p.ExitCode)): $stdout $stderr"
    }

    [pscustomobject]@{
        ExitCode = $p.ExitCode
        StdOut   = $stdout
        StdErr   = $stderr
    }
}

function Invoke-TvAdbRaw {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string[]]$AdbArgs)
    Invoke-TvAdb -AdbArgs $AdbArgs -Raw
}
