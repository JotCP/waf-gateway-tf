# Getting Started

This guide walks you through deploying the Check Point CloudGuard WAF Lab from scratch on a Windows workstation.

---

## 1. Install Required Software

### 1.1 Terraform

Download and install Terraform >= 1.5 from [developer.hashicorp.com/terraform/install](https://developer.hashicorp.com/terraform/install).

Verify the installation:

```powershell
terraform version
```

Expected output: `Terraform v1.x.x` (1.5 or later).

### 1.2 AWS CLI

Download and install from [docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html).

Verify:

```powershell
aws --version
```

### 1.3 Visual Studio Code (optional)

Install from [code.visualstudio.com](https://code.visualstudio.com/). Install the **HashiCorp Terraform** extension for syntax highlighting and autocompletion.

---

## 2. Get the Repository

### Option A — Git

```powershell
git clone https://github.com/JotCP/waf-gw-aws.git
cd waf-gw-aws
```

### Option B — ZIP download

Download the ZIP from GitHub, extract it, and open the folder in VS Code or PowerShell.

---

## 3. Open the Project

```powershell
code c:\path\to\waf-gw-aws
```

Or open a PowerShell terminal and navigate to the project folder:

```powershell
cd c:\path\to\waf-gw-aws
```

---

## 4. Configure AWS Authentication

If you already have AWS CLI configured, skip to step 4.2 to verify.

### 4.1 Set up credentials

Run the AWS CLI configuration wizard:

```powershell
aws configure
```

You will be prompted for:

| Prompt | What to enter |
|--------|---------------|
| AWS Access Key ID | Your IAM access key |
| AWS Secret Access Key | Your IAM secret key |
| Default region name | `eu-west-3` (or your preferred region) |
| Default output format | `json` |

> If your organization uses AWS IAM Identity Center (SSO), follow your organization's SSO login instructions instead.

### 4.2 Verify AWS access

```powershell
aws sts get-caller-identity
```

Expected output:

```json
{
    "UserId": "AIDAEXAMPLE",
    "Account": "123456789012",
    "Arn": "arn:aws:iam::123456789012:user/your-username"
}
```

If this fails, check your credentials and network connectivity.

---

## 5. Configure Infinity Portal API Credentials

### 5.1 Create an API key

1. Log in to the [Check Point Infinity Portal](https://portal.checkpoint.com/).
2. Navigate to **Global Settings** → **API Keys**.
3. Click **New** to create a new API key.
4. Configure:
   - **Service**: `Infinity Policy`
   - **Role**: `Admin`
5. Click **Create**.
6. **Copy the Client ID and Secret Key immediately** — the secret is shown only once.

### 5.2 Set environment variables

In your PowerShell session, set the credentials:

```powershell
$env:INEXT_CLIENT_ID = "your-client-id-here"
$env:INEXT_ACCESS_KEY = "your-secret-key-here"
```

> These variables are session-scoped. You must set them each time you open a new PowerShell window.
>
> To persist them across sessions (current user only):
> ```powershell
> [System.Environment]::SetEnvironmentVariable("INEXT_CLIENT_ID", "your-client-id", "User")
> [System.Environment]::SetEnvironmentVariable("INEXT_ACCESS_KEY", "your-secret-key", "User")
> ```
> Close and reopen PowerShell after setting persistent variables.

### 5.3 Choose the Infinity Portal region

The default region is `eu` (European portal). If your Infinity Portal tenant is in a different region, you will set it in `terraform.tfvars` (step 6).

Supported regions: `eu`, `us`, `in`, `au`, `ae`, `ca`.

> The Infinity Portal region is independent of the AWS deployment region. You can deploy AWS resources in `eu-west-3` while using the `us` Infinity Portal.

---

## 6. Create Configuration Files

Copy the example files:

```powershell
Copy-Item terraform.tfvars.example terraform.tfvars
Copy-Item applications.auto.tfvars.example applications.auto.tfvars
```

---

## 7. Find Your Public IP Address

You need your public IP address to restrict WAF access to your machine.

```powershell
(Invoke-WebRequest -Uri "https://checkip.amazonaws.com" -UseBasicParsing).Content.Trim()
```

This returns your IP, for example: `203.0.113.42`.

---

## 8. Edit terraform.tfvars

Open `terraform.tfvars` in VS Code or any text editor. The only **required** change is `trusted_cidrs`:

```hcl
trusted_cidrs = ["203.0.113.42/32"]
```

Replace `203.0.113.42` with the IP from step 7. The `/32` means only your exact IP is allowed.

> To allow a range (e.g., your office network): `["198.51.100.0/24"]`
>
> To allow multiple IPs: `["203.0.113.42/32", "198.51.100.10/32"]`

All other settings have sensible defaults. See [configuration.md](configuration.md) for advanced options.

---

## 9. Review applications.auto.tfvars (Optional)

The example file enables all five applications with default settings. No changes are needed for a standard deployment.

To start without GenAI (faster deployment, lower resource use), set:

```hcl
genai = {
  enabled = false
  # ... rest unchanged
}
```

---

## 10. Initialize Terraform

```powershell
terraform init
```

Expected output ends with:

```
Terraform has been successfully initialized!
```

If this fails with provider errors, check your internet connection. The Infinity Next provider is downloaded from the Terraform Registry.

---

## 11. Review the Terraform Plan

```powershell
terraform plan
```

This shows what resources will be created without making any changes. Review the output to verify:

- Two EC2 instances (WAF + backend)
- One VPC with public and private subnets
- Security groups, NAT gateway, etc.
- Infinity Next resources (Docker profile, web app assets, practice)

> The plan may show sensitive values as `(sensitive value)`. This is expected for the WAF registration token.

---

## 12. Deploy the Lab

### Option A — Using the deployment script (recommended)

```powershell
.\scripts\Deploy-Lab.ps1
```

The script will:
1. Validate prerequisites (Terraform, AWS CLI, credentials)
2. Initialize Terraform
3. Generate and display a plan
4. Ask for your confirmation before applying
5. Apply the infrastructure
6. Publish and enforce the WAF configuration
7. Display application URLs and test commands
8. Optionally update your hosts file

### Option B — Manual Terraform commands

```powershell
terraform apply
```

Type `yes` when prompted. After the apply completes, publish and enforce the WAF configuration:

```powershell
terraform apply -var="publish=true" -var="enforce=true" -auto-approve
```

---

## 13. Wait for Initialization

After `terraform apply` completes, the backend EC2 needs a few minutes to:

- Install Docker
- Pull container images
- Start all applications
- Download the SLM model (if GenAI is enabled)

The SSM-based reconciliation runs automatically. You can monitor progress by connecting to the backend instance:

```powershell
# Get the backend instance ID from Terraform output
$backendId = terraform output -raw backend_instance_id

# Connect via SSM
aws ssm start-session --target $backendId --region eu-west-3
```

Once connected, check the reconciliation log:

```bash
tail -f /var/log/app-reconcile.log
```

---

## 14. Access the Applications

### Option A — Update your hosts file (recommended)

Run as Administrator:

```powershell
.\scripts\Update-LabHosts.ps1
```

Then open in your browser:

- http://juice.waf.test
- http://dvwa.waf.test
- http://demo.waf.test
- http://wordpress.waf.test
- http://genai.waf.test

### Option B — Use curl with --resolve (no admin needed)

Get the WAF public IP:

```powershell
$wafIp = terraform output -raw waf_public_ip
```

Test each application:

```powershell
curl.exe --resolve juice.waf.test:80:$wafIp http://juice.waf.test/
curl.exe --resolve dvwa.waf.test:80:$wafIp http://dvwa.waf.test/
curl.exe --resolve demo.waf.test:80:$wafIp http://demo.waf.test/
curl.exe --resolve wordpress.waf.test:80:$wafIp http://wordpress.waf.test/
curl.exe --resolve genai.waf.test:80:$wafIp http://genai.waf.test/
```

---

## 15. Validate the Deployment

```powershell
.\scripts\Test-Lab.ps1
```

The script checks:
- EC2 instances are running
- WAF health endpoint responds
- Each application is reachable through the WAF
- GenAI health and chat API (if enabled)

---

## 16. Configure GenAI Security (Manual Step)

The Infinity Next Terraform provider does not support GenAI-specific security configuration. You must configure it manually in the Infinity Portal:

1. Log in to the [Infinity Portal](https://portal.checkpoint.com/).
2. Navigate to **Policy** → **Assets**.
3. Find the GenAI asset (named `aws-waf-lab-genai`).
4. Edit the asset and go to the **GenAI** tab.
5. Configure:
   - **Request URI**: `/api/chat`
   - **Prompt Location**: `body.message`
   - **Mode**: `Learn` (start with detection, switch to `Prevent` later)
6. Click **Enforce** to apply changes.

See [genai-security-lab.md](genai-security-lab.md) for detailed testing scenarios.

---

## 17. Destroy the Lab

When you are done:

```powershell
.\scripts\Destroy-Lab.ps1
```

This removes all AWS resources and Infinity Next configuration. After destruction:
- No AWS costs remain
- The lab can be recreated by running `Deploy-Lab.ps1` again

---

## Next Steps

- [Application Management](application-management.md) — add, remove, or modify applications
- [GenAI Security Lab](genai-security-lab.md) — test GenAI security features
- [Configuration](configuration.md) — all available settings
- [Troubleshooting](troubleshooting.md) — common issues and solutions
