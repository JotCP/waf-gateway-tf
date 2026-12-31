# Application Management

All applications are defined in a single file: `applications.auto.tfvars`. This file controls both the Docker containers on the backend and the WAF assets in the Infinity Portal.

## How It Works

- Each application entry maps to a Docker Compose service profile and an Infinity Next web app asset.
- Setting `enabled = true` deploys the container and creates the WAF asset.
- Setting `enabled = false` removes both.
- Neither EC2 instance is recreated when you add, remove, or modify applications.
- Docker Compose profiles control which services run. Only services whose profile matches an enabled application key are started.

## Operations

### Disable an Application

Edit `applications.auto.tfvars`:

```hcl
dvwa = {
  enabled = false       # was true
  hostname       = "dvwa.waf.test"
  container_port = 80
  backend_port   = 8081
  protocol       = "http"
  waf_policy     = "default"
}
```

Deploy the change:

```powershell
.\scripts\Deploy-Lab.ps1
```

**What happens:**
- The DVWA container and its database container are stopped and removed.
- The `aws-waf-lab-dvwa` WAF asset is deleted from the Infinity Portal.
- The backend port 8081 security group rule is removed.
- Other applications are not affected.
- Docker volumes for DVWA data are removed by default.

**Verify:**
- `terraform output enabled_applications` no longer lists `dvwa`.
- The DVWA WAF asset is gone from the Infinity Portal.

### Re-enable an Application

Set `enabled = true` again and deploy. The container and WAF asset are recreated. Any previous application data (database content, uploads) is lost unless you configured volume retention.

### Add a New Application

Add an entry to `applications.auto.tfvars`:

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

For a custom Docker image, provide the full image name in `image`. For the five predefined apps (juiceshop, dvwa, demo, wordpress, genai), the image is set automatically if left empty.

Preview changes before applying:

```powershell
terraform plan
```

Confirm that:
- No EC2 instance shows as being recreated.
- A new `inext_web_app_asset.app["myapp"]` is being created.
- A new security group rule for port 8085 is being added.

Apply:

```powershell
.\scripts\Deploy-Lab.ps1
```

**After deploying:**

1. Add the hostname to your hosts file or use `curl --resolve`:
   ```powershell
   .\scripts\Update-LabHosts.ps1
   # or
   curl.exe --resolve myapp.waf.test:80:<WAF_IP> http://myapp.waf.test/
   ```

2. The new Docker Compose service must also exist in the `docker-compose.yml` template. For generic apps using standard images, you may need to add a service block to `templates/docker-compose.yml` with the matching profile name.

### Remove an Application

Delete the entry from `applications.auto.tfvars` entirely, or set `enabled = false`.

Deploy:

```powershell
.\scripts\Deploy-Lab.ps1
```

The container, WAF asset, security group rule, and hosts entry are all cleaned up.

### Change a Hostname

Edit the `hostname` field:

```hcl
demo = {
  enabled        = true
  hostname       = "landing.waf.test"   # was demo.waf.test
  container_port = 80
  backend_port   = 8082
  protocol       = "http"
  waf_policy     = "default"
}
```

Deploy and update your hosts file:

```powershell
.\scripts\Deploy-Lab.ps1
.\scripts\Update-LabHosts.ps1
```

The WAF asset URL is updated automatically.

### Change a Docker Image Version

Edit the `image` field:

```hcl
juiceshop = {
  enabled        = true
  hostname       = "juice.waf.test"
  container_port = 3000
  backend_port   = 3000
  image          = "bkimminich/juice-shop:v16.0.0"   # pin a version
  protocol       = "http"
  waf_policy     = "default"
}
```

Deploy. The container is recreated with the new image. The WAF asset is unchanged.

### Change the WAF Protection Mode

The `waf_default_mode` variable in `terraform.tfvars` controls the global default:

```hcl
waf_default_mode = "Prevent"   # was "Learn"
```

This changes the `main_mode` on all WAF assets. Deploy to apply.

## Verifying Changes

After any change:

1. Run `terraform plan` to preview what will change.
2. Confirm no EC2 instance replacement (`must be replaced` should not appear for the instances).
3. Deploy and check:
   ```powershell
   terraform output enabled_applications
   terraform output application_urls
   .\scripts\Test-Lab.ps1
   ```

## Data and Volume Behavior

- **Disabling** an application removes its Docker volumes by default (database data is lost).
- **Re-enabling** recreates the application from scratch.
- WordPress and DVWA databases are initialized automatically on first start.
- GenAI model data is removed when GenAI is disabled (unless `retain_model_cache = true`).

## Constraints

- Backend ports must be unique across all applications.
- Hostnames must be unique across all applications.
- The `genai` key has special handling for Ollama and the chatbot container.
- Adding a truly custom application (not one of the five predefined types) requires adding a matching service block in the Docker Compose template.
