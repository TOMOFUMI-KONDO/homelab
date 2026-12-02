data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

locals {
  name   = "homelab"
  region = data.aws_region.current.region

  # Created by github-actions/. The apply role can create and change only roles under it.
  permissions_boundary_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:policy/homelab-eks-boundary"
}
