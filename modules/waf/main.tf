# -----------------------------------------------------------------------------
# IAM Role for WAF EC2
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

resource "aws_iam_role" "waf" {
  name_prefix        = "${var.name_prefix}-waf-"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "waf_ssm" {
  role       = aws_iam_role.waf.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "waf" {
  name_prefix = "${var.name_prefix}-waf-"
  role        = aws_iam_role.waf.name

  tags = var.tags
}

# -----------------------------------------------------------------------------
# AMI — Latest Ubuntu 22.04
# -----------------------------------------------------------------------------

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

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

resource "aws_instance" "waf" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [var.security_group_id]
  iam_instance_profile   = aws_iam_instance_profile.waf.name
  availability_zone      = var.availability_zone

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required" # IMDSv2
  }

  root_block_device {
    volume_size = var.volume_size
    volume_type = "gp3"
    encrypted   = true
  }

  user_data = templatefile("${path.module}/../../templates/waf-bootstrap.sh.tftpl", {
    waf_token = var.waf_token
  })

  tags = merge(var.tags, { Name = "${var.name_prefix}-waf" })

  lifecycle {
    ignore_changes = [ami, user_data]
  }
}
