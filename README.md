# Check Point CloudGuard WAF — AWS Terraform Lab

A complete, disposable lab for deploying and testing **Check Point CloudGuard WAF** on AWS.
Deploy five protected web applications — including a GenAI chatbot — with full Terraform automation.

## What This Lab Does

- Deploys a **CloudGuard WAF reverse proxy** (Docker standalone) on an EC2 instance in a public subnet
- Deploys **five backend web applications** on a second EC2 instance in a private subnet
- Manages WAF assets, security practices, and policy enforcement through the **Infinity Next Terraform provider**
- Supports independent application lifecycle: add, remove, or modify apps without recreating infrastructure

## Architecture

```mermaid
graph TB
    subgraph "Windows Workstation"
        TF[Terraform]
    end

    TF -->|AWS Provider| AWS
    TF -->|Infinity Next Provider| INEXT[Infinity Portal]

    subgraph AWS["AWS Cloud — eu-west-3"]
        IGW[Internet Gateway]
        subgraph PUB["Public Subnet — 10.100.1.0/24"]
            WAF["EC2 01 — CloudGuard WAF<br/>HTTP :80"]
        end
        subgraph PRIV["Private Subnet — 10.100.2.0/24"]
            BACK["EC2 02 — Docker Compose"]
        end
        NAT[NAT Gateway]
    end

    IGW --> WAF
    WAF -->|Private HTTP| BACK
    PRIV --> NAT --> IGW
```

### Backend Applications

| # | Application | Hostname | Port | Purpose |
|---|------------|----------|------|---------|
| 1 | OWASP Juice Shop | juice.waf.test | 3000 | OWASP Top 10, API security testing |
| 2 | DVWA | dvwa.waf.test | 8081 | Vulnerability testing, WAF demos |
| 3 | Nginx Demo | demo.waf.test | 8082 | Legitimate traffic, false-positive analysis |
| 4 | WordPress | wordpress.waf.test | 8083 | CMS protection, reverse proxy testing |
| 5 | GenAI Chatbot | genai.waf.test | 8084 | GenAI security: prompt injection, data leakage |

## Prerequisites

- [ ] AWS account with admin permissions
- [ ] [Terraform](https://developer.hashicorp.com/terraform/install) >= 1.5
- [ ] [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) configured
- [ ] Check Point Infinity Portal account with CloudGuard WAF activated
- [ ] Infinity Policy API key (Client ID + Secret Key)
- [ ] Your public IP address (for access control)

See [docs/getting-started.md](docs/getting-started.md) for detailed setup instructions.

## Quick Start

```powershell
# 1. Clone and configure
git clone https://github.com/JotCP/waf-gw-aws.git
cd waf-gw-aws
Copy-Item terraform.tfvars.example terraform.tfvars
Copy-Item applications.auto.tfvars.example applications.auto.tfvars

# 2. Edit terraform.tfvars — set your trusted_cidrs (public IP)
# 3. Set Infinity Next credentials
$env:INEXT_CLIENT_ID = "your-client-id"
$env:INEXT_ACCESS_KEY = "your-access-key"

# 4. Deploy
.\scripts\Deploy-Lab.ps1

# 5. Validate
.\scripts\Test-Lab.ps1
```

## Access Applications

After deployment, add hosts entries or use `curl --resolve`:

```powershell
# Using hosts file (requires admin)
.\scripts\Update-LabHosts.ps1

# Or use curl directly
curl.exe --resolve juice.waf.test:80:<WAF_IP> http://juice.waf.test/
```

## Application Management

All applications are defined in `applications.auto.tfvars`.

**Disable an application:**
```hcl
genai = {
  enabled = false   # change to false
  # ... rest unchanged
}
```

**Add a new application:**
```hcl
myapp = {
  enabled        = true
  hostname       = "myapp.waf.test"
  container_port = 80
  backend_port   = 8085
  image          = "nginx:latest"
  protocol       = "http"
  waf_policy     = "default"
}
```

Then run `.\scripts\Deploy-Lab.ps1`.

## Enable/Disable GenAI

Set `enabled = true` or `false` for the `genai` entry in `applications.auto.tfvars`, then deploy.
When disabled, Ollama, the model data, and the WAF asset are removed automatically.

## Destroy Everything

```powershell
.\scripts\Destroy-Lab.ps1
```

All AWS resources and Infinity Next WAF configuration are removed. No recurring costs remain.

## Estimated AWS Costs (eu-west-3)

| Duration | Cost (approx.) |
|----------|---------------|
| 4 hours | ~$0.70 |
| 8 hours | ~$1.40 |
| 24 hours | ~$4.10 |
| Monthly (continuous) | ~$124 |

Check Point licensing costs are separate. See [docs/configuration.md](docs/configuration.md#cost-estimation) for details.

## Known Limitations

1. **GenAI Security configuration** requires manual Infinity Portal setup (not in Terraform provider v1.6.1). See [docs/genai-security-lab.md](docs/genai-security-lab.md).
2. **Publish/enforce is tenant-wide** — use a dedicated Infinity Portal tenant for this lab.
3. **HTTP only** (Phase 1) — HTTPS support planned. See [docs/future-https.md](docs/future-https.md).
4. **SmolLM2 360M** provides basic responses suitable for security testing, not production AI.

## Documentation

| Guide | Description |
|-------|-------------|
| [Getting Started](docs/getting-started.md) | Full setup and first deployment |
| [Architecture](docs/architecture.md) | Infrastructure and traffic flow diagrams |
| [Configuration](docs/configuration.md) | All variables and settings |
| [Application Management](docs/application-management.md) | Add, remove, modify applications |
| [GenAI Security Lab](docs/genai-security-lab.md) | GenAI setup, testing, and security scenarios |
| [Provider Capabilities](docs/provider-capabilities.md) | Infinity Next provider feature matrix |
| [Troubleshooting](docs/troubleshooting.md) | Common issues and solutions |
| [Future HTTPS](docs/future-https.md) | Phase 2 roadmap for TLS |

## Official References

- [CloudGuard WAF Documentation](https://waf-doc.inext.checkpoint.com/)
- [Infinity Next Terraform Provider](https://registry.terraform.io/providers/CheckPointSW/infinity-next/latest/docs)
- [Provider GitHub](https://github.com/CheckPointSW/terraform-provider-infinity-next)
- [Check Point CloudGuard WAF](https://www.checkpoint.com/cloudguard/waf/)
