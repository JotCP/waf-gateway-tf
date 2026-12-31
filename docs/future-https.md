# Future HTTPS — Phase 2 Roadmap

This document describes the planned HTTPS implementation for the lab. **Phase 2 is not yet implemented.** The current lab operates over HTTP only.

## Overview

Phase 2 will add TLS termination directly on the CloudGuard WAF container, using a local private Certificate Authority.

### Target Traffic Flow

```
Client → HTTPS → CloudGuard WAF (TLS termination) → HTTP → Backend
```

Optional future enhancement:

```
Client → HTTPS → CloudGuard WAF → HTTPS → Backend
```

## Reserved Variables

These variables are already defined in `variables.tf` with validation rules that prevent them from being enabled until the implementation is complete:

| Variable | Default | Purpose |
|----------|---------|---------|
| `enable_https` | `false` | Enable HTTPS listener on the WAF |
| `enable_http_redirect` | `false` | Redirect HTTP to HTTPS |
| `enable_backend_tls` | `false` | Encrypt WAF-to-backend traffic |
| `lab_domain` | `waf.test` | Base domain for certificates |

## Certificate Strategy

### Local Private Root CA

- A private Root Certificate Authority is created on the **Windows workstation** using OpenSSL.
- The Root CA private key **never leaves the workstation** and is **never transferred to AWS**.
- The Root CA persists across lab deployments (it is not part of the disposable AWS infrastructure).
- The Root CA certificate is imported into the Windows certificate store for browser trust.

### Wildcard Certificate

- A wildcard certificate for `*.waf.test` is generated and signed by the local Root CA.
- This covers all application hostnames without individual certificates.
- Individual per-application certificates are also possible.

### What Gets Transferred to AWS

Only these files are securely transferred to the WAF instance:

- Server certificate (public)
- Server private key
- CA certificate chain (public)

The Root CA private key stays on the workstation.

### No External Dependencies

- No public domain name required.
- No paid certificates required.
- No AWS Certificate Manager (ACM) required.
- No additional reverse proxy or load balancer for TLS termination.

## Implementation Plan

### 1. Certificate Generation Module

A new Terraform module or PowerShell script will:

1. Check if a local Root CA exists; create one if not.
2. Generate a wildcard certificate for `*.waf.test`.
3. Store certificates in a local directory (e.g., `certs/`).

### 2. Certificate Import to WAF

The CloudGuard WAF standalone container supports certificate mounting:

```
-v /path/to/certs:/appsec/etc/certs/
```

Certificates can be mounted into the container at startup or imported through the Infinity Portal.

The `inext_web_app_asset` resource supports `mtls` blocks for certificate data, which may be usable for server certificates.

### 3. WAF Configuration Changes

- Enable port 443 on the WAF security group.
- Add HTTPS URLs to `inext_web_app_asset` resources.
- Configure `redirect_to_https = true` on assets.
- Update proxy settings for TLS.

### 4. WordPress Configuration

- Update `WORDPRESS_CONFIG_EXTRA` to detect HTTPS via `X-Forwarded-Proto`.
- Set `WP_HOME` and `WP_SITEURL` to use HTTPS.

### 5. Backend TLS (Optional)

- Generate backend server certificates signed by the same Root CA.
- Mount certificates on the backend containers.
- Configure WAF upstream URLs to use HTTPS.
- Enable `proxySslVerify` in proxy settings.

## Certificate Testing Scenarios

| Scenario | Description |
|----------|-------------|
| Valid wildcard certificate | Normal HTTPS access with `*.waf.test` |
| Individual hostname certificate | Per-app certificate instead of wildcard |
| Self-signed certificate | Browser warning behavior |
| Expired certificate | Verify WAF and browser behavior |
| Wrong hostname certificate | SNI mismatch testing |
| Certificate rotation | Replace certificate without downtime |
| HTTP-to-HTTPS redirect | Verify 301/302 redirect |
| Backend TLS verification | WAF validates backend certificate |

## Constraints

- HTTPS activation should not require recreating either EC2 instance.
- No separate AWS infrastructure project is needed.
- The same `applications.auto.tfvars` configuration controls HTTP and HTTPS behavior.
- The certificate module will be added alongside the existing modules, not as a replacement.

## Files to Create (Phase 2)

```
modules/
  certificates/        # Certificate generation and management
    main.tf
    variables.tf
    outputs.tf

scripts/
  New-LabCertificates.ps1   # Generate Root CA and wildcard cert

certs/                 # Local certificate storage (gitignored)
  ca.key               # Root CA private key (NEVER on AWS)
  ca.crt               # Root CA certificate
  wildcard.key          # Wildcard private key
  wildcard.crt          # Wildcard certificate
```
