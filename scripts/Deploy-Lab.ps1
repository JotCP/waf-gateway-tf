#Requires -Version 5.1
<#
.SYNOPSIS
    Deploy the Check Point CloudGuard WAF Lab.
.DESCRIPTION
    Validates prerequisites, runs Terraform, deploys applications,
    publishes WAF configuration, and displays access information.
#>

[CmdletBinding()]
param(
    [switch]$SkipHostsUpdate,
    [switch]$AutoApprove
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
$ProjectDir = Split-Path -Parent $ScriptDir

Push-Location $ProjectDir
try {
    # =========================================================================
    # 1. Validate prerequisites
    # =========================================================================
    Write-Host "`n=== Check Point CloudGuard WAF Lab — Deployment ===" -ForegroundColor Cyan

    Write-Host "`n--- Checking prerequisites ---"

    # Terraform
    if (-not (Get-Command terraform -ErrorAction SilentlyContinue)) {
        Write-Error "Terraform is not installed or not in PATH."
    }
    $tfVersion = (terraform version -json | ConvertFrom-Json).terraform_version
    Write-Host "  Terraform: $tfVersion" -ForegroundColor Green

    # AWS CLI
    if (-not (Get-Command aws -ErrorAction SilentlyContinue)) {
        Write-Error "AWS CLI is not installed or not in PATH."
    }
    Write-Host "  AWS CLI: installed" -ForegroundColor Green

    # Configuration files
    if (-not (Test-Path "terraform.tfvars")) {
        Write-Error "terraform.tfvars not found. Copy terraform.tfvars.example and configure it."
    }
    if (-not (Test-Path "applications.auto.tfvars")) {
        Write-Error "applications.auto.tfvars not found. Copy applications.auto.tfvars.example and configure it."
    }
    Write-Host "  Configuration files: found" -ForegroundColor Green

    # =========================================================================
    # 2. Validate AWS authentication
    # =========================================================================
    Write-Host "`n--- Validating AWS authentication ---"
    try {
        $identity = aws sts get-caller-identity --output json | ConvertFrom-Json
        Write-Host "  AWS Account: $($identity.Account)" -ForegroundColor Green
        Write-Host "  AWS User:    $($identity.Arn)" -ForegroundColor Green
    }
    catch {
        Write-Error "AWS authentication failed. Configure AWS CLI credentials."
    }

    # =========================================================================
    # 3. Validate Infinity Next authentication
    # =========================================================================
    Write-Host "`n--- Validating Infinity Next credentials ---"
    if (-not $env:INEXT_CLIENT_ID -or -not $env:INEXT_ACCESS_KEY) {
        Write-Warning "INEXT_CLIENT_ID and/or INEXT_ACCESS_KEY environment variables not set."
        Write-Warning "Set them before running this script:"
        Write-Warning '  $env:INEXT_CLIENT_ID = "your-client-id"'
        Write-Warning '  $env:INEXT_ACCESS_KEY = "your-access-key"'
        Write-Error "Infinity Next credentials are required."
    }
    Write-Host "  INEXT_CLIENT_ID: set" -ForegroundColor Green
    Write-Host "  INEXT_ACCESS_KEY: set" -ForegroundColor Green

    # =========================================================================
    # 4. Initialize Terraform
    # =========================================================================
    Write-Host "`n--- Initializing Terraform ---"
    terraform init -upgrade
    if ($LASTEXITCODE -ne 0) { Write-Error "Terraform init failed." }

    # =========================================================================
    # 5. Validate configuration
    # =========================================================================
    Write-Host "`n--- Validating Terraform configuration ---"
    terraform validate
    if ($LASTEXITCODE -ne 0) { Write-Error "Terraform validation failed." }

    # =========================================================================
    # 6. Plan
    # =========================================================================
    Write-Host "`n--- Generating Terraform plan ---"
    terraform plan -out=tfplan
    if ($LASTEXITCODE -ne 0) { Write-Error "Terraform plan failed." }

    # =========================================================================
    # 7. Apply
    # =========================================================================
    if (-not $AutoApprove) {
        Write-Host "`n" -NoNewline
        $confirm = Read-Host "Apply this plan? (yes/no)"
        if ($confirm -ne 'yes') {
            Write-Host "Deployment cancelled." -ForegroundColor Yellow
            return
        }
    }

    Write-Host "`n--- Applying Terraform plan ---"
    terraform apply tfplan
    if ($LASTEXITCODE -ne 0) { Write-Error "Terraform apply failed." }

    # =========================================================================
    # 8. Publish and Enforce WAF configuration
    # =========================================================================
    Write-Host "`n--- Publishing and enforcing WAF configuration ---"
    terraform apply -var="publish=true" -var="enforce=true" -auto-approve
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "WAF publish/enforce failed. You may need to run this manually:"
        Write-Warning '  terraform apply -var="publish=true" -var="enforce=true"'
    }

    # =========================================================================
    # 9. Display results
    # =========================================================================
    Write-Host "`n=== Deployment Complete ===" -ForegroundColor Green
    Write-Host ""

    $wafIp = (terraform output -raw waf_public_ip)
    Write-Host "WAF Public IP: $wafIp" -ForegroundColor Cyan
    Write-Host ""

    Write-Host "--- Application URLs ---" -ForegroundColor Cyan
    $urls = terraform output -json application_urls | ConvertFrom-Json
    $urls.PSObject.Properties | ForEach-Object {
        Write-Host "  $($_.Name): $($_.Value)"
    }

    Write-Host "`n--- Hosts File Entries ---" -ForegroundColor Cyan
    $hosts = terraform output -raw hosts_file_entries
    Write-Host $hosts

    Write-Host "`n--- curl Test Commands (no hosts file needed) ---" -ForegroundColor Cyan
    $curlCmds = terraform output -json curl_test_commands | ConvertFrom-Json
    $curlCmds.PSObject.Properties | ForEach-Object {
        Write-Host "  $($_.Value)"
    }

    # =========================================================================
    # 10. Update hosts file
    # =========================================================================
    if (-not $SkipHostsUpdate) {
        Write-Host ""
        $updateHosts = Read-Host "Update Windows hosts file with lab entries? (yes/no)"
        if ($updateHosts -eq 'yes') {
            & "$ScriptDir\Update-LabHosts.ps1"
        }
    }

    Write-Host "`n=== Lab is ready ===" -ForegroundColor Green
}
finally {
    Pop-Location
    if (Test-Path "$ProjectDir\tfplan") {
        Remove-Item "$ProjectDir\tfplan" -Force -ErrorAction SilentlyContinue
    }
}
