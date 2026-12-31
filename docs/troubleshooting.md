# Troubleshooting

## Common Issues

| Symptom | Possible Cause | Verification | Resolution |
|---------|---------------|--------------|------------|
| `terraform init` fails with provider error | Provider version not available or network issue | `terraform providers` | Check internet connectivity. Run `terraform init -upgrade`. |
| `No valid credential sources found` | AWS CLI not configured | `aws sts get-caller-identity` | Run `aws configure` or set `AWS_PROFILE`. See [Getting Started](getting-started.md). |
| `failed to configure provider` (Infinity Next) | Missing or invalid API credentials | `echo $env:INEXT_CLIENT_ID` | Set `INEXT_CLIENT_ID` and `INEXT_ACCESS_KEY` environment variables. |
| `Error: Invalid value for variable "trusted_cidrs"` | No trusted CIDR configured | Check `terraform.tfvars` | Add your public IP: `trusted_cidrs = ["YOUR_IP/32"]`. |
| WAF container not starting | Docker install failed or token invalid | SSM into WAF: `docker ps -a`, `docker logs cloudguard-waf` | Check `/var/log/waf-bootstrap.log`. Verify the token in the Infinity Portal. |
| WAF not registering in Infinity Portal | Token expired, network issue, or wrong region | SSM into WAF: `docker exec cloudguard-waf cpnano -s` | Verify outbound HTTPS (443) is allowed. Check `inext_region` matches your portal. |
| Apps not accessible through WAF | WAF assets not published/enforced, or apps not running | `curl.exe --resolve <host>:80:<WAF_IP> http://<host>/` | Run `terraform apply -var="publish=true" -var="enforce=true"`. Check backend containers. |
| `Could not resolve host` | Hostname not in hosts file | `nslookup juice.waf.test` | Run `.\scripts\Update-LabHosts.ps1` or use `curl --resolve`. |
| WordPress redirect loop | Reverse proxy headers not set | `curl -v --resolve wordpress.waf.test:80:<WAF_IP> http://wordpress.waf.test/` | Verify `WORDPRESS_CONFIG_EXTRA` in docker-compose.yml includes `HTTP_X_FORWARDED_PROTO` handling. |
| Ollama timeout or not ready | Model still downloading or insufficient resources | SSM into backend: `docker logs ollama` | Wait 2-5 min after deploy. Check `docker stats ollama` for resource usage. |
| Model download failure | No outbound internet from private subnet | SSM into backend: `docker exec ollama curl -sf https://ollama.com` | Verify NAT Gateway is operational. Check route tables. |
| `Insufficient memory` or OOM killed | Backend instance too small for all apps + Ollama | `docker stats`, `dmesg \| grep -i oom` | Increase `backend_instance_type` to `t3.xlarge` or reduce `genai_settings.memory_limit`. |
| SSM command failure | SSM Agent not running or IAM role missing | `aws ssm describe-instance-information --region <region>` | Verify IAM instance profile has `AmazonSSMManagedInstanceCore`. Check agent: `systemctl status snap.amazon-ssm-agent.amazon-ssm-agent.service`. |
| Terraform state lock error | Previous apply was interrupted | `terraform force-unlock <LOCK_ID>` | Only use `force-unlock` if you are certain no other operation is running. |
| `Error: Cycle` in terraform plan | Circular module dependency | `terraform graph` | Report the issue. This should not happen with the current module structure. |
| Incomplete destroy — resources remain | Terraform destroy failed partway | AWS Console: check EC2, VPC, EBS, SG. Infinity Portal: check assets. | Re-run `terraform destroy`. For stubborn resources, delete manually in the console. |
| Publish/enforce has no effect | Changes were already published, or no pending changes | Infinity Portal: check pending changes | Re-run with `-var="publish=true" -var="enforce=true"`. |
| GenAI security events not appearing | GenAI engines not configured in portal | Infinity Portal: asset → GenAI tab | Follow the manual setup in [GenAI Security Lab](genai-security-lab.md#genai-security-configuration). |
| Backend app shows 502 Bad Gateway | Backend container crashed or not started | SSM into backend: `docker compose ps`, `docker logs <container>` | Check container health. Restart with `docker compose up -d`. |
| EBS volume full | Model downloads or Docker images filled disk | SSM into instance: `df -h` | Increase `backend_volume_size` or clean unused images: `docker system prune`. |

## Useful Commands

### Connect to instances via SSM

```powershell
# WAF instance
aws ssm start-session --target <WAF_INSTANCE_ID> --region eu-west-3

# Backend instance
aws ssm start-session --target <BACKEND_INSTANCE_ID> --region eu-west-3
```

Get instance IDs from Terraform outputs:

```powershell
terraform output waf_instance_id
terraform output backend_instance_id
```

### Check container status (run on the instance via SSM)

```bash
# Backend
docker compose -f /opt/apps/docker-compose.yml ps
docker compose -f /opt/apps/docker-compose.yml logs <service>

# WAF
docker ps
docker logs cloudguard-waf
docker exec cloudguard-waf cpnano -s
```

### Check WAF agent status

```bash
docker exec cloudguard-waf cpnano -s
```

Look for `Registration status: Registered` and `Policy status: Active`.

### View bootstrap logs

```bash
# WAF
cat /var/log/waf-bootstrap.log

# Backend
cat /var/log/app-bootstrap.log
cat /var/log/app-reconcile.log
```

### Inspect Terraform state

```powershell
terraform state list
terraform state show module.waf_config.inext_web_app_asset.app["juiceshop"]
terraform output
```

### Force re-reconciliation of applications

If the SSM command failed or containers need to be restarted:

```powershell
# Taint the reconciliation trigger to force re-run
terraform taint 'module.applications.terraform_data.app_reconcile'
terraform apply
```
