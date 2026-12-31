#Requires -Version 5.1
#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Update Windows hosts file with lab hostname entries.
.DESCRIPTION
    Adds or removes a dedicated lab section in the Windows hosts file.
    Only modifies the section between the lab markers.
.PARAMETER Remove
    Remove all lab entries instead of adding them.
#>

[CmdletBinding()]
param(
    [switch]$Remove
)

$ErrorActionPreference = 'Stop'

$HostsFile = "$env:SystemRoot\System32\drivers\etc\hosts"
$StartMarker = "# >>> CloudGuard WAF Lab - START"
$EndMarker   = "# <<< CloudGuard WAF Lab - END"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
$ProjectDir = Split-Path -Parent $ScriptDir

# Read current hosts file
$content = Get-Content $HostsFile -Raw

# Remove existing lab section
$pattern = "(?ms)\r?\n?$([regex]::Escape($StartMarker)).*?$([regex]::Escape($EndMarker))\r?\n?"
$content = [regex]::Replace($content, $pattern, "`n")
$content = $content.TrimEnd() + "`n"

if ($Remove) {
    Set-Content -Path $HostsFile -Value $content -NoNewline -Encoding utf8
    Write-Host "Lab entries removed from hosts file." -ForegroundColor Green
    return
}

# Get entries from Terraform
Push-Location $ProjectDir
try {
    $entries = terraform output -raw hosts_file_entries 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $entries) {
        Write-Error "Could not read Terraform outputs. Is the lab deployed?"
    }
}
finally {
    Pop-Location
}

# Build lab section
$labSection = @"

$StartMarker
$entries
$EndMarker
"@

$content = $content.TrimEnd() + "`n" + $labSection + "`n"

Set-Content -Path $HostsFile -Value $content -NoNewline -Encoding utf8
Write-Host "Lab entries added to hosts file:" -ForegroundColor Green
Write-Host $entries
