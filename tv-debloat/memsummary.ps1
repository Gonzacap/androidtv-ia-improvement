<#
.SYNOPSIS
  Resume las medidas de memoria y almacenamiento de una carpeta de auditoría (solo lee archivos locales).
.EXAMPLE
  .\memsummary.ps1 before\post-reboot, after
#>
param([Parameter(Mandatory)][string[]]$Dirs)
foreach ($d in $Dirs) {
    $p = if ([IO.Path]::IsPathRooted($d)) { $d } else { Join-Path $PSScriptRoot $d }
    $mi = Get-Content (Join-Path $p '14-proc-meminfo.txt') -Encoding UTF8
    $kb = { param($k) [int](($mi | Where-Object { $_ -match "^${k}:" }) -replace '\D', '') }
    $dm = Get-Content (Join-Path $p '08-dumpsys-meminfo.txt') -Encoding UTF8
    $free = ($dm | Where-Object { $_ -match '^\s*Free RAM:' }) -replace '^\s*Free RAM:\s*([\d,]+)K.*', '$1' -replace ',', ''
    $used = ($dm | Where-Object { $_ -match '^\s*Used RAM:' }) -replace '^\s*Used RAM:\s*([\d,]+)K.*', '$1' -replace ',', ''
    $zram = ($dm | Where-Object { $_ -match '^\s*ZRAM:' }) -replace '^\s*ZRAM:\s*([\d,]+)K.*', '$1' -replace ',', ''
    $status = ($dm | Where-Object { $_ -match '^Total RAM:' }) -replace '.*\(status (\w+)\).*', '$1'
    $df = Get-Content (Join-Path $p '17-df.txt') -Encoding UTF8 | Where-Object { $_ -match '\s/data$' }
    $ps = Get-Content (Join-Path $p '16-ps.txt') -Encoding UTF8 | Where-Object { $_ -match '^\s*\d' }
    $up = (Get-Content (Join-Path $p '15-uptime.txt') -Encoding UTF8 | Select-Object -Last 1).Trim()
    [pscustomobject]@{
        Medida            = $d
        'MemAvailable MB' = [math]::Round((& $kb 'MemAvailable') / 1024)
        'MemFree MB'      = [math]::Round((& $kb 'MemFree') / 1024)
        'Free RAM MB'     = [math]::Round([double]$free / 1024)
        'Used RAM MB'     = [math]::Round([double]$used / 1024)
        'ZRAM MB'         = [math]::Round([double]$zram / 1024)
        'Estado memoria'  = $status
        'Procesos'        = $ps.Count
        '/data libre'     = ($df -split '\s+')[3]
        'Uptime'          = ($up -replace ',\s+\d+ users?.*', '')
    }
}
