data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region

  state_bucket = "tomokon-homelab-tfstate"
  state_key    = "eks/terraform.tfstate"
  cluster_name = "homelab"

  eks_resource_arns = [
    "arn:aws:eks:${local.region}:${local.account_id}:cluster/${local.cluster_name}",
    "arn:aws:eks:${local.region}:${local.account_id}:nodegroup/${local.cluster_name}/*",
    "arn:aws:eks:${local.region}:${local.account_id}:addon/${local.cluster_name}/*",
    "arn:aws:eks:${local.region}:${local.account_id}:access-entry/${local.cluster_name}/*",
  ]

  log_group_arns = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/eks/${local.cluster_name}/*"]
  kms_key_arns   = ["arn:aws:kms:${local.region}:${local.account_id}:key/*"]
}
