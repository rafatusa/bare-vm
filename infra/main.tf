# ---------------------------------------------------------------------------
# Existing networking (Tier 1: reuse the account's default VPC rather than
# building isolation this workload does not require).
# ---------------------------------------------------------------------------

data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# Pick one subnet deterministically so retries never move the instance.
locals {
  subnet_id = sort(data.aws_subnets.default.ids)[0]
}

# ---------------------------------------------------------------------------
# AMI — Ubuntu 22.04 LTS (Canonical). Looked up, never hardcoded: AMI ids are
# region-specific and are replaced whenever Canonical publishes a new build.
# The SSH user for this image family is "ubuntu" (matches the SSH_USER secret).
# ---------------------------------------------------------------------------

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

# ---------------------------------------------------------------------------
# SSH key pair — registered from the platform-managed public key. This is the
# ONLY injection path: cloud-init seeds authorized_keys from it at launch.
# ---------------------------------------------------------------------------

resource "aws_key_pair" "main" {
  key_name   = "${var.project_name}-key"
  public_key = var.ssh_public_key

  tags = {
    Name = "${var.project_name}-key"
  }
}

# ---------------------------------------------------------------------------
# Security group — SSH for configuration, HTTP for the served page.
# ---------------------------------------------------------------------------

resource "aws_security_group" "web" {
  name        = "${var.project_name}-sg"
  description = "Allow SSH for configuration and HTTP for the web server"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "SSH for Ansible configuration"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.ssh_ingress_cidr]
  }

  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "All outbound (package installation, updates)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-sg"
  }
}

# ---------------------------------------------------------------------------
# The instance.
# ---------------------------------------------------------------------------

resource "aws_instance" "web" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = local.subnet_id
  key_name               = aws_key_pair.main.key_name
  vpc_security_group_ids = [aws_security_group.web.id]

  root_block_device {
    volume_size           = 20
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required" # IMDSv2 only
  }

  tags = {
    Name = "${var.project_name}-web"
  }
}

# ---------------------------------------------------------------------------
# Elastic IP — a stable address so the verify stage and the user get the same
# URL across reboots and re-runs.
# ---------------------------------------------------------------------------

resource "aws_eip" "web" {
  domain   = "vpc"
  instance = aws_instance.web.id

  tags = {
    Name = "${var.project_name}-eip"
  }
}
