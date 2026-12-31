# Infinity Next Provider Capabilities

This document describes the capabilities and limitations of the Check Point Infinity Next Terraform provider as used in this lab.

## Provider Details

| Property | Value |
|----------|-------|
| Provider | `CheckPointSW/infinity-next` |
| Version | `1.6.1` |
| Registry | [registry.terraform.io/providers/CheckPointSW/infinity-next](https://registry.terraform.io/providers/CheckPointSW/infinity-next/latest/docs) |
| Source | [github.com/CheckPointSW/terraform-provider-infinity-next](https://github.com/CheckPointSW/terraform-provider-infinity-next) |
| License | MPL-2.0 |

## Authentication

| Method | Details |
|--------|---------|
| Environment variables | `INEXT_CLIENT_ID` and `INEXT_ACCESS_KEY` (recommended) |
| Provider block | `client_id` and `access_key` attributes (not recommended — values end up in code) |
| Region | `region` attribute or `INEXT_REGION` env var. Values: `eu`, `us`, `in`, `au`, `ae`, `ca` |

API keys are created in the Infinity Portal under **Global Settings → API Keys**, with the **Infinity Policy** service and **Admin** role.

## Available Resources

### Used in This Lab

| Resource | Purpose | Used |
|----------|---------|------|
| `inext_docker_profile` | Docker enforcement profile; outputs `authentication_token` for agent registration | Yes |
| `inext_web_app_asset` | Web application asset with URLs, upstream, proxy settings, practice assignment | Yes |
| `inext_web_app_practice` | Security practice with IPS, web attacks, web bot, file security sub-practices | Yes |
| `inext_log_trigger` | Logging configuration and destinations | Yes |
| `inext_publish_enforce` | Triggers publish and enforce operations | Yes |

### Available but Not Used

| Resource | Purpose |
|----------|---------|
| `inext_appsec_gateway_profile` | VM-based gateway profile (AWS, Azure, VMware, HyperV) |
| `inext_embedded_profile` | Embedded agent profile |
| `inext_kubernetes_profile` | Kubernetes agent profile |
| `inext_web_api_asset` | API asset (similar to web app asset but for APIs) |
| `inext_web_api_practice` | API security practice |
| `inext_exceptions` | Security exceptions |
| `inext_trusted_sources` | Trusted source IP definitions |
| `inext_rate_limit_practice` | Rate limiting practice |
| `inext_web_user_response` | Custom user response pages |
| `inext_access_token` | Access token management |

## Publish and Enforce

Changes made through the provider are staged, not live. They must be explicitly published and enforced.

### Constraints

- **Only ONE `inext_publish_enforce` resource** is allowed per provider/account.
- It **must** include `depends_on` listing all other Infinity Next resources, so it runs last.
- It is triggered by passing `-var="publish=true" -var="enforce=true"` to `terraform apply`.
- By default (`publish = false`, `enforce = false`), it does nothing.

### Behavior

- **Publish** pushes the staged configuration to all profiles (or specific ones via `profile_ids`).
- **Enforce** activates the published configuration on connected agents.
- If `profile_ids` is empty, all profiles are enforced.
- **Publish/enforce is tenant-wide** — it may push unrelated pending changes from other users of the same Infinity Portal tenant. Use a dedicated tenant for this lab.

### CLI Alternative

The `inext` CLI can also publish and enforce outside of Terraform:

```bash
inext publish
inext enforce
```

The CLI uses the same environment variables for authentication.

## Feature Matrix

| Feature | Terraform Native | API/CLI Fallback | Manual Portal |
|---------|:---:|:---:|:---:|
| Docker profile creation | ✅ | | |
| Agent registration token | ✅ (computed output) | | |
| Web app asset (URL, upstream, proxy) | ✅ | | |
| Web app practice (IPS, web attacks, bot, file) | ✅ | | |
| Log trigger configuration | ✅ | | |
| Publish and enforce | ✅ | ✅ CLI | |
| Exceptions | ✅ | | |
| Trusted sources | ✅ | | |
| Rate limiting | ✅ | | |
| Custom response pages | ✅ | | |
| **GenAI Security engines** | ❌ | ❌ Not documented | ✅ Required |
| **GenAI practice configuration** | ❌ | ❌ Not documented | ✅ Required |
| **Certificate import** | ❌ | ⚠️ File mount | ⚠️ Portal |
| **Agent deregistration** | ❌ | ❌ | ✅ Manual |
| Profile deletion on destroy | ✅ | | |
| Asset deletion on destroy | ✅ | | |

## Key Limitations

### No GenAI Resources

The provider has no resources or attributes for GenAI Security configuration. The `inext_web_app_practice` supports only: `ips`, `web_attacks`, `web_bot`, and `file_security`. GenAI engines (prompt injection prevention, data leakage prevention, content control) must be configured manually in the Infinity Portal after the asset is created by Terraform.

### Tenant-Wide Publish

`inext_publish_enforce` publishes all pending changes in the tenant, not just those from this Terraform workspace. This can inadvertently push changes made by other users or tools. Mitigation: use a dedicated Infinity Portal tenant for this lab.

### No Certificate Import

Certificate management is not exposed in the provider. For future HTTPS (Phase 2), certificates will need to be mounted via Docker volume or imported through the Infinity Portal.

### No Agent Deregistration

There is no provider resource to deregister an agent. When the WAF EC2 instance is destroyed, the agent stops reporting. It can be manually removed from the Infinity Portal, or it will eventually be marked as disconnected.

### Deletion Behavior

When `terraform destroy` runs:
- `inext_web_app_asset` resources are deleted from the Infinity Portal.
- `inext_web_app_practice` resources are deleted.
- `inext_docker_profile` is deleted.
- **Deletions should be followed by publish/enforce** to ensure the removed configuration is propagated. The `Destroy-Lab.ps1` script handles this sequence.

## Official Documentation

- [Provider README](https://github.com/CheckPointSW/terraform-provider-infinity-next)
- [Provider Registry Docs](https://registry.terraform.io/providers/CheckPointSW/infinity-next/latest/docs)
- [Advanced Examples](https://github.com/CheckPointSW/terraform-provider-infinity-next/tree/main/examples/advanced)
- [inext CLI](https://github.com/CheckPointSW/infinity-next-terraform-cli)
