# Latest Amazon Linux 2023 for Graviton
data "aws_ssm_parameter" "al2023_arm64" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

data "aws_vpc" "vpc" {
  default = true
}

resource "aws_instance" "instance" {
  ami                    = data.aws_ssm_parameter.al2023_arm64.value
  iam_instance_profile   = aws_iam_instance_profile.instance.name
  instance_type          = var.instance_type
  vpc_security_group_ids = [aws_security_group.instance.id]

  user_data = templatefile("${path.module}/bootstrap.sh", {
    username        = var.username
    flake           = var.flake
    authorized_keys = join("\n", var.ssh_public_keys)
  })

  # Re-running the bootstrap means a fresh instance; keep the existing one
  # (and its home directory) when only the script changes.
  user_data_replace_on_change = false

  root_block_device {
    volume_size = var.root_volume_size
    volume_type = "gp3"
    encrypted   = true
  }

  metadata_options {
    http_tokens = "required" # IMDSv2 only
  }

  tags = {
    Name = var.name
  }

  lifecycle {
    # Don't replace the instance every time a new AL2023 AMI is published
    ignore_changes = [ami]
  }
}

# No inbound rules: access is through SSM Session Manager only
resource "aws_security_group" "instance" {
  name        = var.name
  description = "Egress only; connect via SSM"
  vpc_id      = data.aws_vpc.vpc.id

  egress {
    from_port        = 0
    to_port          = 0
    protocol         = "-1"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"]
  }
}

# IAM role so the SSM agent (preinstalled on AL2023) can register
data "aws_iam_policy_document" "ec2_assume_role" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "instance" {
  name               = var.name
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json
}

resource "aws_iam_role_policy_attachment" "instance_ssm" {
  role       = aws_iam_role.instance.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "instance" {
  name = var.name
  role = aws_iam_role.instance.name
}
