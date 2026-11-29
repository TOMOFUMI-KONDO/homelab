data "aws_availability_zones" "available" {
  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

locals {
  vpc_cidr = "10.0.0.0/16"
  azs      = slice(data.aws_availability_zones.available.names, 0, 3)
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "6.8.0"

  name = local.name
  cidr = local.vpc_cidr

  azs             = local.azs
  private_subnets = [for k, v in local.azs : cidrsubnet(local.vpc_cidr, 4, k)]
  public_subnets  = [for k, v in local.azs : cidrsubnet(local.vpc_cidr, 8, k + 48)]

  enable_nat_gateway = true
  single_nat_gateway = true

  public_subnet_tags = {
    "kubernetes.io/role/elb" = 1
  }

  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = 1
  }

  tags = local.tags
}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "21.30.2"

  name                   = local.name
  kubernetes_version     = "1.37"
  endpoint_public_access = true

  enable_cluster_creator_admin_permissions = true

  compute_config = {
    enabled    = true
    node_pools = ["general-purpose", "system"]
  }

  # Auto Mode nodes ship their own networking and node-local DNS. These add-ons are only for the
  # managed node group below, which cannot reach the node-local DNS of Auto Mode.
  addons = {
    vpc-cni = {
      addon_version  = "v1.22.4-eksbuild.14"
      before_compute = true
    }
    kube-proxy = {
      addon_version = "v1.37.0-eksbuild.39"
    }
    coredns = {
      addon_version = "v1.14.7-eksbuild.35"
    }
  }

  # KubeVirt needs /dev/kvm, which only .metal instances expose. Auto Mode cannot run a custom
  # node OS, so the metal nodes live in a managed node group that stays at 0 nodes until a VM is needed.
  eks_managed_node_groups = {
    kubevirt-metal = {
      ami_type       = "AL2023_x86_64_STANDARD"
      capacity_type  = "SPOT"
      instance_types = ["c5n.metal", "m5zn.metal", "m5.metal", "c5.metal"]

      min_size     = 0
      max_size     = 1
      desired_size = 0

      labels = {
        "tomokon.net/kubevirt-metal" = "true"
      }

      taints = {
        kubevirt-metal = {
          key    = "tomokon.net/kubevirt-metal"
          value  = "true"
          effect = "NO_SCHEDULE"
        }
      }
    }
  }

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  tags = local.tags
}
