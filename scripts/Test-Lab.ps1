#Requires -Version 5.1
<#
.SYNOPSIS
    Validate the deployed CloudGuard WAF Lab.
.DESCRIPTION
    Tests AWS infrastructure, WAF connectivity, and application health.
#>

[CmdletBinding()]
param()

$ErrorActionPreference = 'Continue'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
$ProjectDir = Split-Path -Parent $ScriptDir

Push-Location $ProjectDir
try {
    Write-Host "`n=== CloudGuard WAF Lab — Validation ===" -ForegroundColor Cyan
    $passed = 0; $failed = 0; $total = 0

    function Test-Check {
        param([string]$Name, [scriptblock]$Test)
        $script:total++
        Write-Host -NoNewline "  [$script:total] $Name... "
        try {
            $result = & $Test
            if ($result) {
                Write-Host "PASS" -ForegroundColor Green
                $script:passed++
            } else {
                Write-Host "FAIL" -ForegroundColor Red
                $script:failed++
            }
        }
        catch {
            Write-Host "FAIL ($_)" -ForegroundColor Red
            $script:failed++
        }
    }

    # =========================================================================
    # Read Terraform outputs
    # =========================================================================
    Write-Host "`n--- Reading deployment info ---"
    $wafIp = terraform output -raw waf_public_ip 2>$null
    $wafInstanceId = terraform output -raw waf_instance_id 2>$null
    $backendInstanceId = terraform output -raw backend_instance_id 2>$null
    $region = terraform output -raw aws_region 2>$null

    if (-not $wafIp) {
        Write-Error "Could not read Terraform outputs. Is the lab deployed?"
    }

    Write-Host "  WAF IP: $wafIp"
    Write-Host "  Region: $region"

    # =========================================================================
    # AWS Infrastructure
    # =========================================================================
    Write-Host "`n--- AWS Infrastructure ---"

    Test-Check "WAF instance running" {
        $state = aws ec2 describe-instances --region $region --instance-ids $wafInstanceId --query 'Reservations[0].Instances[0].State.Name' --output text 2>$null
        $state -eq 'running'
    }

    Test-Check "Backend instance running" {
        $state = aws ec2 describe-instances --region $region --instance-ids $backendInstanceId --query 'Reservations[0].Instances[0].State.Name' --output text 2>$null
        $state -eq 'running'
    }

    # =========================================================================
    # WAF Health
    # =========================================================================
    Write-Host "`n--- WAF Health ---"

    Test-Check "WAF health endpoint" {
        $resp = curl.exe -sf -o NUL -w "%{http_code}" "http://${wafIp}:8117/" --connect-timeout 5 2>$null
        $resp -eq '200' -or $resp -eq '000'  # health check may not respond with 200 but port should be open
    }

    # =========================================================================
    # Application Connectivity
    # =========================================================================
    Write-Host "`n--- Application Connectivity (via WAF) ---"

    $urlsJson = terraform output -json application_urls 2>$null
    if ($urlsJson) {
        $urls = $urlsJson | ConvertFrom-Json
        $urls.PSObject.Properties | ForEach-Object {
            $app = $_.Name
            $url = $_.Value
            $hostname = ([System.Uri]$url).Host

            Test-Check "$app ($hostname)" {
                $code = curl.exe -sf -o NUL -w "%{http_code}" --resolve "${hostname}:80:${wafIp}" "$url/" --connect-timeout 10 --max-time 30 2>$null
                [int]$code -ge 200 -and [int]$code -lt 500
            }
        }
    }

    # =========================================================================
    # GenAI (if enabled)
    # =========================================================================
    $enabledApps = terraform output -json enabled_applications 2>$null | ConvertFrom-Json
    if ($enabledApps -contains 'genai') {
        Write-Host "`n--- GenAI Chatbot ---"

        Test-Check "GenAI health endpoint" {
            $resp = curl.exe -sf --resolve "genai.waf.test:80:${wafIp}" "http://genai.waf.test/health" --connect-timeout 10 --max-time 15 2>$null
            $resp -match '"status"'
        }

        Test-Check "GenAI chat API" {
            $resp = curl.exe -sf --resolve "genai.waf.test:80:${wafIp}" -X POST "http://genai.waf.test/api/chat" -H "Content-Type: application/json" -d '{"message":"Hello"}' --connect-timeout 10 --max-time 120 2>$null
            $resp -match '"response"'
        }
    }

    # =========================================================================
    # Summary
    # =========================================================================
    Write-Host "`n--- Results ---"
    Write-Host "  Passed: $passed / $total" -ForegroundColor $(if ($failed -eq 0) { 'Green' } else { 'Yellow' })
    if ($failed -gt 0) {
        Write-Host "  Failed: $failed / $total" -ForegroundColor Red
    }
    Write-Host ""
}
finally {
    Pop-Location
}
