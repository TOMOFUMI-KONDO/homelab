# The provider is shared by every repository in the account, so this state only reads it.
data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

locals {
  repository = "TOMOFUMI-KONDO/homelab"

  roles = {
    plan  = "pull_request"
    apply = "ref:refs/heads/main"
  }
}

data "aws_iam_policy_document" "assume" {
  for_each = local.roles

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [data.aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${local.repository}:${each.value}"]
    }
  }
}

resource "aws_iam_role" "terraform" {
  for_each = local.roles

  name               = "homelab-terraform-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.assume[each.key].json
}
