data "aws_availability_zones" "available" {
  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

locals {
  vpc_cidr = "10.0.0.0/16"
  azs      = slice(data.aws_availability_zones.available.names, 0, 3)

  # Each half of the VPC leaves room for more subnets of its kind.
  private_cidr = cidrsubnet(local.vpc_cidr, 1, 0)
  public_cidr  = cidrsubnet(local.vpc_cidr, 1, 1)
}

# Flow logs would need their own IAM role and log group, and wider apply role and boundary permissions.
#trivy:ignore:AWS-0178
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "6.8.0"

  name = local.name
  cidr = local.vpc_cidr

  azs             = local.azs
  private_subnets = [for k, v in local.azs : cidrsubnet(local.private_cidr, 3, k)]
  public_subnets  = [for k, v in local.azs : cidrsubnet(local.public_cidr, 7, k)]

  enable_nat_gateway = true
  single_nat_gateway = true

  public_subnet_tags = {
    "kubernetes.io/role/elb" = 1
  }

  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = 1
  }
}
