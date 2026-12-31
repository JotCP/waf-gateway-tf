#Requires -Version 5.1
<#
.SYNOPSIS
    Destroy the Check Point CloudGuard WAF Lab.
.DESCRIPTION
    Removes all lab-owned AWS resources and Infinity Next configuration.
#>

[CmdletBinding()]
param(
    [switch]$SkipHostsCleanup,
    [switch]$AutoApprove
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
$ProjectDir = Split-Path -Parent $ScriptDir

Push-Location $ProjectDir
try {
    Write-Host "`n=== Check Point CloudGuard WAF Lab — Destruction ===" -ForegroundColor Red

    if (-not (Test-Path ".terraform")) {
        Write-Error "Terraform not initialized. Run Deploy-Lab.ps1 first or run 'terraform init'."
    }

    # =========================================================================
    # 1. Show destruction plan
    # =========================================================================
    Write-Host "`n--- Generating destruction plan ---"
    terraform plan -destroy
    if ($LASTEXITCODE -ne 0) { Write-Error "Terraform destroy plan failed." }

    # =========================================================================
    # 2. Confirm
    # =========================================================================
    if (-not $AutoApprove) {
        Write-Host "`n" -NoNewline
        Write-Host "WARNING: This will destroy ALL lab resources (AWS + Check Point WAF config)." -ForegroundColor Red
        $confirm = Read-Host "Type 'destroy' to confirm"
        if ($confirm -ne 'destroy') {
            Write-Host "Destruction cancelled." -ForegroundColor Yellow
            return
        }
    }

    # =========================================================================
    # 3. Destroy
    # =========================================================================
    Write-Host "`n--- Destroying lab resources ---"

    if ($AutoApprove) {
        terraform destroy -auto-approve
    }
    else {
        terraform destroy
    }

    if ($LASTEXITCODE -ne 0) {
        Write-Warning "Terraform destroy encountered errors."
        Write-Warning "Some resources may need manual cleanup."
        Write-Warning "Check the Infinity Portal for orphaned assets."
    }

    # =========================================================================
    # 4. Clean up hosts file
    # =========================================================================
    if (-not $SkipHostsCleanup) {
        Write-Host ""
        $cleanHosts = Read-Host "Remove lab entries from Windows hosts file? (yes/no)"
        if ($cleanHosts -eq 'yes') {
            & "$ScriptDir\Update-LabHosts.ps1" -Remove
        }
    }

    Write-Host "`n=== Lab destroyed ===" -ForegroundColor Green
    Write-Host "Verify in the AWS Console that no resources remain."
    Write-Host "Verify in the Infinity Portal that no orphaned assets remain."
}
finally {
    Pop-Location
}
