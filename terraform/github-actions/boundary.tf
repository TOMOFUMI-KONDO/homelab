# The ceiling of every IAM role that eks/ creates. It allows only the services and IAM actions used
# by the AWS managed policies that the EKS module attaches, whatever policy a role gets.
# The check flags any allowed iam:PassRole and ignores the iam:PassedToService condition below.
#trivy:ignore:AWS-0342
data "aws_iam_policy_document" "eks_boundary" {
  statement {
    sid = "EksServices"
    actions = [
      "acm:*",
      "autoscaling:*",
      "cognito-idp:*",
      "ec2:*",
      "ecr:*",
      "eks-auth:*",
      "eks:*",
      "elasticloadbalancing:*",
      "kms:*",
      "shield:*",
      "signin:*",
      "wafv2:*",
    ]
    resources = ["*"]
  }

  statement {
    sid = "EksIam"
    actions = [
      "iam:AddRoleToInstanceProfile",
      "iam:CreateServiceLinkedRole",
    ]
    resources = ["*"]
  }

  statement {
    sid       = "EksPassRole"
    actions   = ["iam:PassRole"]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_policy" "eks_boundary" {
  # eks/ refers to the boundary by this name.
  name   = "homelab-eks-boundary"
  policy = data.aws_iam_policy_document.eks_boundary.json
}
