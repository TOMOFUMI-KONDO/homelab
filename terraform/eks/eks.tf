# The provider default tags miss the cluster primary security group, which EKS creates, and the
# instances launched from the node group launch template. The module tags them from these inputs.
data "aws_default_tags" "current" {}

# kubectl reaches the public endpoint, and allowed_source_cidrs limits who can.
# The metal nodes reach image registries and AWS APIs through the NAT gateway.
#trivy:ignore:AWS-0040
#trivy:ignore:AWS-0104
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "21.30.2"

  name                         = local.name
  kubernetes_version           = "1.37"
  endpoint_public_access       = true
  endpoint_public_access_cidrs = var.allowed_source_cidrs
  enabled_log_types            = ["api", "audit", "authenticator", "controllerManager", "scheduler"]

  cluster_tags = data.aws_default_tags.current.tags

  iam_role_permissions_boundary      = local.permissions_boundary_arn
  iam_role_additional_policies       = { auto_mode_tags = aws_iam_policy.auto_mode_tags.arn }
  node_iam_role_permissions_boundary = local.permissions_boundary_arn

  access_entries = {
    cluster-admin = {
      principal_arn = aws_iam_role.cluster_admin.arn

      policy_associations = {
        cluster-admin = {
          policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = {
            type = "cluster"
          }
        }
      }
    }
  }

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

      iam_role_permissions_boundary = local.permissions_boundary_arn
      launch_template_tags          = data.aws_default_tags.current.tags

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
}
