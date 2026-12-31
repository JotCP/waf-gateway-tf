# Configuration Guide

This guide documents every configurable variable in the lab. For a standard deployment, you only need to edit two files:

- `terraform.tfvars` — infrastructure settings
- `applications.auto.tfvars` — application definitions

## Required Parameters

Only one parameter has no default and **must** be set before deployment:

| Variable | Description | Example |
|----------|-------------|---------|
| `trusted_cidrs` | Your public IP(s) with /32. Controls who can reach the WAF. | `["203.0.113.42/32"]` |

Find your public IP: https://checkip.amazonaws.com

## AWS Settings

| Variable | Description | Default | Required |
|----------|-------------|---------|----------|
| `aws_region` | AWS region for all resources | `eu-west-3` | No |
| `aws_profile` | AWS CLI profile name (null = default credentials) | `null` | No |
| `availability_zone` | AZ for all resources (empty = region + "a") | `""` | No |
| `project_name` | Prefix for resource names and tags | `aws-waf-lab` | No |
| `environment` | Environment tag | `lab` | No |

### Networking

| Variable | Description | Default |
|----------|-------------|---------|
| `vpc_cidr` | VPC CIDR block | `10.100.0.0/16` |
| `public_subnet_cidr` | Public subnet (WAF) | `10.100.1.0/24` |
| `private_subnet_cidr` | Private subnet (backend) | `10.100.2.0/24` |

### EC2 Instances

| Variable | Description | Default |
|----------|-------------|---------|
| `waf_instance_type` | WAF gateway instance type | `t3.small` |
| `waf_volume_size` | WAF EBS volume in GB | `20` |
| `backend_instance_type` | Backend server instance type | `t3.large` |
| `backend_volume_size` | Backend EBS volume in GB | `30` |

> **Sizing note:** `t3.large` (8 GB RAM) is recommended when GenAI is enabled. Without GenAI, `t3.medium` (4 GB) is sufficient. Changing the instance type recreates the EC2 instance.

## Check Point Infinity Next Settings

| Variable | Description | Default |
|----------|-------------|---------|
| `inext_region` | Infinity Portal region (eu, us, in, au, ae, ca) | `eu` |
| `waf_profile_name` | Name for the Docker enforcement profile | `aws-waf-lab-profile` |
| `waf_default_mode` | Default protection mode: `Learn` (detect) or `Prevent` | `Learn` |

### Authentication

Credentials are passed via environment variables — never put them in `.tf` or `.tfvars` files:

```powershell
$env:INEXT_CLIENT_ID = "your-client-id"
$env:INEXT_ACCESS_KEY = "your-access-key"
```

To create an API key:

1. Log in to the Infinity Portal.
2. Go to **Global Settings → API Keys**.
3. Click **New** and select **Infinity Policy** as the service.
4. Set the role to **Admin**.
5. Copy the **Client ID** and **Secret Key** (shown once only).

## Application Configuration

Applications are defined in `applications.auto.tfvars` as a map. This file controls both Docker deployment and WAF asset creation.

Each entry has these fields:

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `enabled` | bool | Yes | Whether the app is deployed |
| `hostname` | string | Yes | Public hostname (e.g., `juice.waf.test`) |
| `container_port` | number | Yes | Port the container listens on |
| `backend_port` | number | Yes | Port exposed on the backend host |
| `image` | string | No | Docker image (empty = built-in default) |
| `protocol` | string | No | `http` (default) |
| `waf_policy` | string | No | WAF practice to assign: `default` |
| `env_vars` | map(string) | No | Extra environment variables |

See [Application Management](application-management.md) for add/remove/modify examples.

## GenAI Settings

The `genai_settings` block controls the chatbot and language model. It only applies when the `genai` application is enabled.

| Setting | Type | Default | Description |
|---------|------|---------|-------------|
| `model` | string | `smollm2:360m` | Ollama model identifier |
| `streaming` | bool | `false` | Disable for WAF inspection |
| `context_length` | number | `2048` | SLM context window size |
| `retain_model_cache` | bool | `false` | Keep model data when GenAI is disabled |
| `request_timeout` | number | `120` | Inference timeout in seconds |
| `cpu_limit` | string | `"2.0"` | CPU cores limit for Ollama |
| `memory_limit` | string | `"2g"` | Memory limit for Ollama |

## Future HTTPS Settings (Phase 2 — Not Implemented)

These variables are reserved. Validation rules prevent enabling them until Phase 2 is implemented.

| Variable | Default | Description |
|----------|---------|-------------|
| `enable_https` | `false` | Enable HTTPS on the WAF |
| `enable_http_redirect` | `false` | Redirect HTTP to HTTPS |
| `enable_backend_tls` | `false` | TLS between WAF and backend |
| `lab_domain` | `waf.test` | Base domain for applications |

See [Future HTTPS](future-https.md) for the roadmap.

## Tags

| Variable | Type | Default | Description |
|----------|------|---------|-------------|
| `extra_tags` | map(string) | `{}` | Additional tags for all resources |

The following tags are applied automatically to all resources:

- `Project` = value of `project_name`
- `Environment` = value of `environment`
- `ManagedBy` = `terraform`

## Cost Estimation

Estimated costs for the `eu-west-3` (Paris) region. Prices are approximate and may vary.

### Hourly Breakdown

| Resource | Hourly Cost |
|----------|------------|
| t3.small (WAF) | ~$0.023 |
| t3.large (Backend with GenAI) | ~$0.092 |
| NAT Gateway | ~$0.048 |
| Public IPv4 address | ~$0.005 |
| EBS (2x gp3 volumes) | ~$0.004 |
| **Total** | **~$0.17** |

### Duration Estimates

| Duration | AWS Cost |
|----------|----------|
| 4 hours | ~$0.70 |
| 8 hours | ~$1.40 |
| 24 hours | ~$4.10 |
| Monthly (continuous) | ~$124 |

### Without GenAI

Using `t3.medium` for the backend instead of `t3.large` saves ~$0.046/hr:

| Duration | AWS Cost |
|----------|----------|
| 4 hours | ~$0.50 |
| Monthly (continuous) | ~$89 |

### Notes

- **Check Point licensing** is separate from AWS costs. Costs depend on your license type (trial, PAYG, enterprise). Not included above.
- **After destruction:** $0 — all resources are removed, no recurring charges.
- **Data transfer:** ~$0.09/GB outbound, minimal for lab use.
- **Burstable instances (t3):** sustained high CPU usage (Ollama inference) may consume burst credits at ~$0.05/vCPU-hour above baseline.
- Disabling GenAI releases runtime resources but does not reduce the EC2 hourly price unless you also change `backend_instance_type`.
