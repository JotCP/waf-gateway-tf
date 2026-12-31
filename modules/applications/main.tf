# -----------------------------------------------------------------------------
# Locals
# -----------------------------------------------------------------------------

locals {
  enabled_apps  = { for k, v in var.applications : k => v if v.enabled }
  genai_enabled = try(var.applications["genai"].enabled, false)

  # Resolve images: use explicit image if set, otherwise default
  app_images = {
    for k, v in local.enabled_apps : k => (
      v.image != "" ? v.image : lookup(var.default_images, k, "")
    )
  }

  # Docker Compose profiles to activate
  compose_profiles = join(",", keys(local.enabled_apps))

  # Build .env content
  env_lines = concat(
    ["COMPOSE_PROFILES=${local.compose_profiles}"],
    [for k, v in local.enabled_apps : "${upper(k)}_IMAGE=${local.app_images[k]}"],
    [for k, v in local.enabled_apps : "${upper(k)}_PORT=${v.backend_port}"],
    [
      "DVWA_DB_PASSWORD=${random_password.dvwa_db.result}",
      "WORDPRESS_DB_PASSWORD=${random_password.wordpress_db.result}",
      "WORDPRESS_ADMIN_PASSWORD=${random_password.wordpress_admin.result}",
      "GENAI_MODEL=${var.genai_settings.model}",
      "GENAI_CONTEXT_LENGTH=${var.genai_settings.context_length}",
      "GENAI_CPU_LIMIT=${var.genai_settings.cpu_limit}",
      "GENAI_MEMORY_LIMIT=${var.genai_settings.memory_limit}",
      "GENAI_TIMEOUT=${var.genai_settings.request_timeout}",
      "GENAI_STREAMING=${var.genai_settings.streaming}",
    ]
  )

  env_content = join("\n", local.env_lines)

  # Hash for change detection
  compose_hash = sha256(jsonencode({
    apps           = local.enabled_apps
    images         = local.app_images
    genai_settings = var.genai_settings
  }))
}

# -----------------------------------------------------------------------------
# Random passwords for databases
# -----------------------------------------------------------------------------

resource "random_password" "dvwa_db" {
  length  = 16
  special = false
}

resource "random_password" "wordpress_db" {
  length  = 16
  special = false
}

resource "random_password" "wordpress_admin" {
  length  = 16
  special = false
}

# -----------------------------------------------------------------------------
# IAM Role for Backend EC2
# -----------------------------------------------------------------------------

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "backend" {
  name_prefix        = "${var.name_prefix}-backend-"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
  tags               = var.tags
}

resource "aws_iam_role_policy_attachment" "backend_ssm" {
  role       = aws_iam_role.backend.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# Allow reading SSM parameters
data "aws_iam_policy_document" "backend_ssm_params" {
  statement {
    actions   = ["ssm:GetParameter", "ssm:GetParameters"]
    resources = ["arn:aws:ssm:*:*:parameter/${var.name_prefix}/*"]
  }
}

resource "aws_iam_role_policy" "backend_ssm_params" {
  name_prefix = "${var.name_prefix}-ssm-params-"
  role        = aws_iam_role.backend.id
  policy      = data.aws_iam_policy_document.backend_ssm_params.json
}

resource "aws_iam_instance_profile" "backend" {
  name_prefix = "${var.name_prefix}-backend-"
  role        = aws_iam_role.backend.name
  tags        = var.tags
}

# -----------------------------------------------------------------------------
# AMI — Latest Ubuntu 22.04
# -----------------------------------------------------------------------------

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# -----------------------------------------------------------------------------
# EC2 Instance
# -----------------------------------------------------------------------------

resource "aws_instance" "backend" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [var.security_group_id]
  iam_instance_profile   = aws_iam_instance_profile.backend.name
  availability_zone      = var.availability_zone

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    volume_size = var.volume_size
    volume_type = "gp3"
    encrypted   = true
  }

  user_data = templatefile("${path.module}/../../templates/app-bootstrap.sh.tftpl", {
    placeholder = "initial"
  })

  tags = merge(var.tags, { Name = "${var.name_prefix}-backend" })

  lifecycle {
    ignore_changes = [ami, user_data]
  }
}

# -----------------------------------------------------------------------------
# SSM Parameters — store compose config for the backend to consume
# -----------------------------------------------------------------------------

resource "aws_ssm_parameter" "compose_env" {
  name  = "/${var.name_prefix}/compose-env"
  type  = "SecureString"
  value = local.env_content
  tags  = var.tags
}

resource "aws_ssm_parameter" "compose_file" {
  name  = "/${var.name_prefix}/compose-file"
  type  = "String"
  tier  = "Advanced"
  value = file("${path.module}/../../templates/docker-compose.yml")
  tags  = var.tags
}

resource "aws_ssm_parameter" "demo_html" {
  name  = "/${var.name_prefix}/demo-html"
  type  = "String"
  value = file("${path.module}/../../templates/demo-index.html")
  tags  = var.tags
}

resource "aws_ssm_parameter" "genai_app" {
  name  = "/${var.name_prefix}/genai-app"
  type  = "String"
  tier  = "Advanced"
  value = jsonencode({
    dockerfile   = file("${path.module}/../../apps/genai/Dockerfile")
    requirements = file("${path.module}/../../apps/genai/requirements.txt")
    main_py      = file("${path.module}/../../apps/genai/main.py")
    index_html   = file("${path.module}/../../apps/genai/static/index.html")
    style_css    = file("${path.module}/../../apps/genai/static/style.css")
    app_js       = file("${path.module}/../../apps/genai/static/app.js")
  })
  tags = var.tags
}

# -----------------------------------------------------------------------------
# SSM Document for Application Reconciliation
# -----------------------------------------------------------------------------

resource "aws_ssm_document" "app_reconcile" {
  name            = "${var.name_prefix}-app-reconcile"
  document_type   = "Command"
  document_format = "YAML"

  content = yamlencode({
    schemaVersion = "2.2"
    description   = "Reconcile Docker Compose applications on the backend server"
    parameters = {
      paramPrefix = {
        type        = "String"
        description = "SSM Parameter name prefix"
      }
      genaiEnabled = {
        type    = "String"
        default = "false"
      }
      genaiModel = {
        type    = "String"
        default = "smollm2:360m"
      }
    }
    mainSteps = [
      {
        action = "aws:runShellScript"
        name   = "reconcileApps"
        inputs = {
          timeoutSeconds = "900"
          runCommand = [
            "#!/bin/bash",
            "set -euo pipefail",
            "exec > >(tee /var/log/app-reconcile.log) 2>&1",
            "echo '=== App reconciliation started at '$(date -u)' ==='",
            "",
            "for i in $(seq 1 30); do docker info >/dev/null 2>&1 && break; sleep 5; done",
            "",
            "REGION=$(curl -sf http://169.254.169.254/latest/meta-data/placement/region)",
            "PREFIX='{{ paramPrefix }}'",
            "",
            "echo 'Deploying configuration files...'",
            "aws ssm get-parameter --name \"$PREFIX/compose-env\" --with-decryption --region $REGION --query 'Parameter.Value' --output text > /opt/apps/.env",
            "aws ssm get-parameter --name \"$PREFIX/compose-file\" --region $REGION --query 'Parameter.Value' --output text > /opt/apps/docker-compose.yml",
            "aws ssm get-parameter --name \"$PREFIX/demo-html\" --region $REGION --query 'Parameter.Value' --output text > /opt/apps/demo-index.html",
            "",
            "# Deploy GenAI app files",
            "mkdir -p /opt/apps/genai/static",
            "GENAI_JSON=$(aws ssm get-parameter --name \"$PREFIX/genai-app\" --region $REGION --query 'Parameter.Value' --output text)",
            "echo \"$GENAI_JSON\" | jq -r '.dockerfile'   > /opt/apps/genai/Dockerfile",
            "echo \"$GENAI_JSON\" | jq -r '.requirements' > /opt/apps/genai/requirements.txt",
            "echo \"$GENAI_JSON\" | jq -r '.main_py'      > /opt/apps/genai/main.py",
            "echo \"$GENAI_JSON\" | jq -r '.index_html'   > /opt/apps/genai/static/index.html",
            "echo \"$GENAI_JSON\" | jq -r '.style_css'    > /opt/apps/genai/static/style.css",
            "echo \"$GENAI_JSON\" | jq -r '.app_js'       > /opt/apps/genai/static/app.js",
            "",
            "cd /opt/apps",
            "",
            "# Build GenAI image if enabled",
            "if [ '{{ genaiEnabled }}' = 'true' ]; then",
            "  echo 'Building GenAI chatbot image...'",
            "  docker compose build genai 2>/dev/null || docker build -t genai-chatbot:latest ./genai",
            "fi",
            "",
            "# Deploy containers",
            "docker compose pull --quiet --ignore-buildable 2>/dev/null || true",
            "docker compose up -d --remove-orphans",
            "",
            "# Pull GenAI model if enabled",
            "if [ '{{ genaiEnabled }}' = 'true' ]; then",
            "  echo 'Waiting for Ollama...'",
            "  for i in $(seq 1 90); do",
            "    if docker exec ollama curl -sf http://localhost:11434/api/tags >/dev/null 2>&1; then",
            "      echo 'Pulling model {{ genaiModel }}...'",
            "      docker exec ollama ollama pull '{{ genaiModel }}'",
            "      echo 'Model ready.'",
            "      break",
            "    fi",
            "    sleep 5",
            "  done",
            "fi",
            "",
            "docker compose ps",
            "echo '=== App reconciliation completed at '$(date -u)' ==='"
          ]
        }
      }
    ]
  })

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Trigger reconciliation when application configuration changes
# -----------------------------------------------------------------------------

resource "terraform_data" "app_reconcile" {
  triggers_replace = local.compose_hash

  provisioner "local-exec" {
    interpreter = ["PowerShell", "-Command"]
    command     = <<-PWSH
      $ErrorActionPreference = 'Stop'

      $instanceId = "${aws_instance.backend.id}"
      $docName    = "${aws_ssm_document.app_reconcile.name}"
      $region     = "${var.aws_region}"

      Write-Host "Reconciling applications on $instanceId..."

      $params = @{
        paramPrefix  = @("/${var.name_prefix}")
        genaiEnabled = @("${local.genai_enabled}")
        genaiModel   = @("${var.genai_settings.model}")
      } | ConvertTo-Json -Compress

      $cmdId = (aws ssm send-command --region $region --instance-ids $instanceId --document-name $docName --parameters $params --timeout-seconds 900 --output text --query 'Command.CommandId')

      if (-not $cmdId) { Write-Error "Failed to send SSM command"; exit 1 }
      Write-Host "SSM Command: $cmdId"

      $maxWait = 900; $elapsed = 0
      do {
        Start-Sleep -Seconds 15; $elapsed += 15
        $status = (aws ssm get-command-invocation --region $region --command-id $cmdId --instance-id $instanceId --query 'Status' --output text 2>$null)
        Write-Host "  Status: $status ($elapsed`s)"
      } while ($status -in @('Pending','InProgress','Delayed') -and $elapsed -lt $maxWait)

      if ($status -ne 'Success') {
        $errOut = aws ssm get-command-invocation --region $region --command-id $cmdId --instance-id $instanceId --query 'StandardErrorContent' --output text 2>$null
        Write-Error "Reconciliation failed ($status): $errOut"
        exit 1
      }

      Write-Host "Application reconciliation completed successfully."
    PWSH
  }

  depends_on = [
    aws_instance.backend,
    aws_ssm_parameter.compose_env,
    aws_ssm_parameter.compose_file,
    aws_ssm_parameter.demo_html,
    aws_ssm_parameter.genai_app,
  ]
}
