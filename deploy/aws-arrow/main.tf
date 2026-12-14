terraform {
  # Partial config: pass bucket and key at init, e.g.
  #   terraform init -backend-config=bucket=<bucket> -backend-config=key=arrow/terraform.tfstate
  backend "s3" {
    region       = "us-east-1"
    use_lockfile = true
  }
  required_version = ">= 1.10.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.42.0"
    }
  }
}
