# Architecture

This document explains every component in the lab, why it exists, and how traffic flows between them.

## Infrastructure Overview

```mermaid
graph TB
    CLIENT[Client Browser] -->|HTTP :80| IGW

    subgraph VPC["VPC — 10.100.0.0/16"]
        IGW[Internet Gateway]

        subgraph PUB["Public Subnet — 10.100.1.0/24"]
            WAF["EC2 01<br/>CloudGuard WAF<br/>Ubuntu 22.04 + Docker<br/>checkpoint/cloudguard-appsec-standalone"]
            NAT[NAT Gateway]
        end

        subgraph PRIV["Private Subnet — 10.100.2.0/24"]
            BACK["EC2 02<br/>Backend Server<br/>Ubuntu 22.04 + Docker Compose"]
        end
    end

    IGW --> WAF
    WAF -->|"Private HTTP<br/>:3000 :8081–:8084"| BACK
    BACK -->|Outbound via| NAT
    NAT --> IGW
```

### Why each component exists

| Component | Purpose |
|-----------|---------|
| **VPC** | Isolates the lab from other AWS workloads. All resources live here. |
| **Public subnet** | Hosts the WAF instance, which must be reachable from the Internet. |
| **Private subnet** | Hosts the backend instance, which must NOT be reachable from the Internet. |
| **Internet Gateway** | Allows inbound HTTP to the WAF and outbound traffic from the public subnet. |
| **NAT Gateway** | Gives the private backend outbound Internet access (package updates, Docker image pulls, model downloads) without a public IP. |
| **EC2 01 — WAF** | Runs the CloudGuard WAF as a Docker container. Acts as the HTTP reverse proxy and security inspection point. |
| **EC2 02 — Backend** | Runs all five applications and their supporting services via Docker Compose. |

## Traffic Flow

```mermaid
sequenceDiagram
    participant C as Client Browser
    participant W as CloudGuard WAF (EC2 01)
    participant B as Backend App (EC2 02)

    C->>W: HTTP request to juice.waf.test:80
    Note over W: WAF inspects request<br/>(IPS, web attacks, bot, GenAI)
    alt Request is clean
        W->>B: Forward to 10.100.2.x:3000
        B-->>W: HTTP response
        Note over W: WAF inspects response
        W-->>C: HTTP response
    else Request is malicious
        W-->>C: HTTP 403 Blocked
        Note over W: Security event logged<br/>to Infinity Portal
    end
```

### How hostname routing works

The WAF container runs a managed NGINX reverse proxy. Each application is registered as a **Web Application Asset** in the Infinity Portal with:

- A public URL (e.g., `http://juice.waf.test`)
- An upstream URL pointing to the backend's private IP and port (e.g., `http://10.100.2.x:3000`)

When a request arrives, NGINX matches the `Host` header to an asset and forwards it to the correct backend port. The WAF agent inspects both the request and response inline.

## Management Planes

```mermaid
graph LR
    subgraph WORKSTATION["Windows Workstation"]
        TF[Terraform]
    end

    subgraph AWS_PLANE["AWS Management Plane"]
        EC2[EC2 Instances]
        NET[VPC / Subnets / SGs]
        SSM_SVC[Systems Manager]
    end

    subgraph CP_PLANE["Check Point Management Plane"]
        PORTAL[Infinity Portal]
        ASSETS[WAF Assets]
        PRACTICES[Security Practices]
        PUBLISH[Publish & Enforce]
    end

    TF -->|"hashicorp/aws provider"| AWS_PLANE
    TF -->|"CheckPointSW/infinity-next provider"| CP_PLANE
    PORTAL -->|"Agent token + policies"| EC2
    SSM_SVC -->|"App reconciliation"| EC2
```

### Two providers, two control planes

**AWS provider** manages infrastructure: VPC, subnets, security groups, EC2 instances, NAT Gateway, IAM roles, and SSM documents. This is the data-plane foundation.

**Infinity Next provider** manages the WAF's logical configuration: application assets (what to protect and where to forward), security practices (how to inspect), log triggers (what to log), and publish/enforce (when to activate). None of this touches AWS directly — it configures the Infinity Portal, which the WAF agent on EC2 01 polls for its policy.

**SSM (Systems Manager)** is used instead of SSH for two purposes:
1. Interactive shell access to either EC2 instance for troubleshooting.
2. Running the application reconciliation command on the backend when the Docker Compose configuration changes.

No SSH keys are created or stored. No SSH port is opened in any security group.

## Security Groups

```mermaid
graph LR
    INTERNET[Internet] -->|"HTTP :80<br/>from trusted CIDRs only"| WAF_SG
    WAF_SG -->|":3000, :8081–:8084<br/>(enabled app ports)"| BACKEND_SG
    BACKEND_SG -->|"All outbound<br/>via NAT Gateway"| INTERNET

    WAF_SG[WAF Security Group]
    BACKEND_SG[Backend Security Group]
```

| Rule | Direction | Ports | Source / Destination | Why |
|------|-----------|-------|---------------------|-----|
| WAF ingress | Inbound | 80 | Trusted CIDRs only | Only your IP(s) can reach the WAF. Vulnerable apps are never exposed to the whole Internet. |
| WAF health | Inbound | 8117 | VPC CIDR | Health check endpoint used by the WAF agent. |
| WAF egress | Outbound | All | 0.0.0.0/0 | The WAF needs to reach the Infinity Portal, Docker Hub, and the backend. |
| Backend ingress | Inbound | App ports | WAF Security Group | Only the WAF can reach the backend. No direct Internet access to applications. |
| Backend egress | Outbound | All | 0.0.0.0/0 | Package updates, Docker pulls, model downloads — all routed through the NAT Gateway. |

The backend ingress rules are dynamically created for each enabled application's backend port. When you disable an application, its security group rule is removed.

## EC2 01 — CloudGuard WAF

- **OS:** Ubuntu 22.04 LTS
- **Instance type:** t3.small (2 vCPU, 2 GB RAM) — configurable
- **Subnet:** Public (gets a public IP automatically)
- **Software:** Docker Engine + one container

The WAF runs as the `checkpoint/cloudguard-appsec-standalone` Docker image. This is Check Point's "single Docker" deployment: a managed NGINX reverse proxy and the CloudGuard WAF Nano-Agent bundled in one container.

At boot, the EC2 user data script:
1. Installs Docker.
2. Pulls the `checkpoint/cloudguard-appsec-standalone` image.
3. Starts the container with the registration token from the Terraform-managed Docker Profile.

The container registers itself with the Infinity Portal using the token. After registration, it downloads its assigned policy (assets, practices, enforcement) and begins inspecting traffic.

### Ports

| Port | Protocol | Purpose |
|------|----------|---------|
| 80 | TCP | HTTP reverse proxy — all application traffic |
| 8117 | TCP | WAF agent health check |

## EC2 02 — Backend Applications

- **OS:** Ubuntu 22.04 LTS
- **Instance type:** t3.large (2 vCPU, 8 GB RAM) — configurable
- **Subnet:** Private (no public IP)
- **Software:** Docker Engine + Docker Compose

All five applications and their supporting services run here. Docker Compose uses **profiles** to control which services are active: only enabled applications start.

### Docker Networking

```mermaid
graph TB
    subgraph DOCKER["Docker on EC2 02"]
        subgraph FE["frontend network (bridge)"]
            JS[Juice Shop :3000]
            DV[DVWA :8081]
            NG[Nginx Demo :8082]
            WP[WordPress :8083]
            GN[GenAI Chatbot :8084]
        end

        subgraph DVWA_INT["dvwa-internal (bridge, internal)"]
            DV_DB[DVWA MariaDB]
        end

        subgraph WP_INT["wordpress-internal (bridge, internal)"]
            WP_DB[WordPress MariaDB]
        end

        subgraph GEN_INT["genai-internal (bridge, internal)"]
            OL[Ollama + SmolLM2]
        end
    end

    WAF_EXT[WAF EC2 01] -->|":3000–:8084"| FE
    DV ---|internal only| DVWA_INT
    WP ---|internal only| WP_INT
    GN ---|internal only| GEN_INT
```

| Network | Type | Connected Services | Why |
|---------|------|--------------------|-----|
| **frontend** | Bridge | All 5 application containers | Exposes container ports to the host so the WAF can reach them. |
| **dvwa-internal** | Internal bridge | DVWA + its MariaDB | Database is accessible only to the DVWA container. Not reachable from the host or other containers. |
| **wordpress-internal** | Internal bridge | WordPress + its MariaDB | Same isolation for the WordPress database. |
| **genai-internal** | Internal bridge | GenAI chatbot + Ollama | The Ollama inference API (port 11434) is never exposed outside this network. Prompts go through the chatbot's API, which is inspected by the WAF. |

The `internal: true` flag on the database and Ollama networks means Docker does not create a default gateway, making those networks unreachable from outside their containers. This prevents:
- Direct database access from the WAF or Internet.
- Direct Ollama API access, ensuring all LLM traffic traverses the WAF.

### Docker Volumes

| Volume | Used By | Purpose |
|--------|---------|---------|
| dvwa-db-data | DVWA MariaDB | Database persistence during lab lifetime |
| wordpress-db-data | WordPress MariaDB | Database persistence during lab lifetime |
| wordpress-data | WordPress | WordPress files persistence |
| ollama-data | Ollama | Downloaded model storage |

All volumes are destroyed when the application is disabled (by default). The `retain_model_cache` setting can preserve the Ollama model across GenAI enable/disable cycles.

## Application Reconciliation

When you change `applications.auto.tfvars` and run Terraform, the application module detects the change (via a content hash) and triggers an SSM command on the backend EC2:

1. Terraform writes the new `.env` file (containing image names, ports, passwords, Compose profiles) to an SSM SecureString parameter.
2. An SSM Run Command executes on the backend: it reads the parameter, writes `.env` to disk, and runs `docker compose up -d --remove-orphans`.
3. If GenAI is enabled, the command waits for Ollama to start and pulls the configured model.

This means:
- Neither EC2 instance is recreated.
- Only changed containers restart.
- The process is idempotent — running it again with the same config does nothing.

## Network Diagram Summary

```
Internet
    │
    ▼
Internet Gateway
    │
    ├── Public Subnet (10.100.1.0/24)
    │   ├── EC2 01: CloudGuard WAF (:80, :8117)
    │   └── NAT Gateway
    │
    └── Private Subnet (10.100.2.0/24)
        └── EC2 02: Backend
            ├── Juice Shop (:3000)
            ├── DVWA (:8081) + MariaDB [internal]
            ├── Nginx Demo (:8082)
            ├── WordPress (:8083) + MariaDB [internal]
            └── GenAI Chatbot (:8084) + Ollama [internal]
```
