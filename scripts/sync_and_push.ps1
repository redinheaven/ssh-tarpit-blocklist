#Requires -Version 5.1
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Invoke-Git {
    param([Parameter(Mandatory = $true)][string[]]$GitArguments)

    $output = & git @GitArguments
    if ($LASTEXITCODE -ne 0) {
        throw ('Git command failed (exit {0}): git {1}' -f $LASTEXITCODE, ($GitArguments -join ' '))
    }
    return $output
}

$repoRoot = Split-Path -Parent $PSScriptRoot
Push-Location -LiteralPath $repoRoot
try {
    $branch = Invoke-Git -GitArguments @('branch', '--show-current')
    if ($branch -ne 'main') {
        throw 'Run this script from a checkout on the main branch.'
    }

    $stats = Get-Content -Raw -LiteralPath 'stats.json' -Encoding UTF8 | ConvertFrom-Json
    $numberFields = @(
        'total_unique_ips', 'endlessh_unique_ips', 'fail2ban_unique_ips',
        'endlessh_total_attempts', 'endlessh_trapped_hours'
    )
    $culture = [System.Globalization.CultureInfo]::InvariantCulture
    $values = @{}
    foreach ($field in $numberFields) {
        $property = $stats.PSObject.Properties[$field]
        if ($null -eq $property -or $null -eq $property.Value) {
            throw ('Missing required statistic: {0}' -f $field)
        }
        $value = [decimal]::Parse([string]::Format($culture, '{0}', $property.Value), $culture)
        if ($value -lt 0 -or ($field -ne 'endlessh_trapped_hours' -and $value -ne [decimal]::Truncate($value))) {
            throw ('Invalid statistic: {0}' -f $field)
        }
        $format = if ($field -eq 'endlessh_trapped_hours') { '#,##0.############################' } else { 'N0' }
        $values[$field] = $value.ToString($format, $culture)
    }
    $updatedProperty = $stats.PSObject.Properties['updated_at']
    if ($null -eq $updatedProperty -or [string]::IsNullOrWhiteSpace([string]$updatedProperty.Value)) {
        throw 'Missing required statistic: updated_at'
    }
    $updatedAt = [string]$updatedProperty.Value
    if ($updatedAt -notmatch '^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2} [+-]\d{2}:\d{2}$') {
        throw 'Invalid updated_at timestamp; expected YYYY-MM-DD HH:mm:ss +HH:mm.'
    }

    $readmePath = Join-Path $repoRoot 'README.md'
    $readme = [System.IO.File]::ReadAllText($readmePath)
    $startMarker = '<!-- STATS_START -->'
    $endMarker = '<!-- STATS_END -->'
    if ([regex]::Matches($readme, [regex]::Escape($startMarker)).Count -ne 1 -or
        [regex]::Matches($readme, [regex]::Escape($endMarker)).Count -ne 1) {
        throw 'README.md must contain exactly one pair of statistics markers.'
    }
    $start = $readme.IndexOf($startMarker, [System.StringComparison]::Ordinal) + $startMarker.Length
    $end = $readme.IndexOf($endMarker, [System.StringComparison]::Ordinal)
    if ($end -lt $start) {
        throw 'README.md statistics markers are out of order.'
    }
    $newline = if ($readme.Contains("`r`n")) { "`r`n" } else { "`n" }
    $rows = @(
        '| Metric | Value |'
        '| --- | ---: |'
        ('| Total unique IPs | {0} |' -f $values['total_unique_ips'])
        ('| endlessh IPs | {0} |' -f $values['endlessh_unique_ips'])
        ('| Fail2ban IPs | {0} |' -f $values['fail2ban_unique_ips'])
        ('| Total attempts (endlessh) | {0} |' -f $values['endlessh_total_attempts'])
        ('| Total trapped hours (endlessh) | {0} |' -f $values['endlessh_trapped_hours'])
        ('| Updated at | {0} |' -f $updatedAt)
    )
    $updatedReadme = $readme.Substring(0, $start) + $newline + ($rows -join $newline) + $newline + $readme.Substring($end)
    if ($updatedReadme -cne $readme) {
        [System.IO.File]::WriteAllText($readmePath, $updatedReadme, [System.Text.UTF8Encoding]::new($false))
    }

    $trackedFiles = @('blocklist.txt', 'stats.json', 'README.md')
    $status = Invoke-Git -GitArguments (@('status', '--porcelain') + $trackedFiles)
    if (-not $status) {
        Write-Output 'No blocklist, statistics, or README changes to publish.'
        return
    }

    Invoke-Git -GitArguments (@('add', '--') + $trackedFiles)
    $message = 'chore: update blocklist ({0})' -f (Get-Date -Format 'yyyy-MM-dd')
    Invoke-Git -GitArguments (@('commit', '--only', '-m', $message, '--') + $trackedFiles)
    Invoke-Git -GitArguments @('push', 'origin', 'main')
}
finally {
    Pop-Location
}
