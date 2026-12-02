# The Auto Mode managed policies do not let the cluster role put user defined tags, such as those
# from the StorageClass and the envoy Service annotation, on the EBS volumes and NLBs it creates.
# See https://docs.aws.amazon.com/eks/latest/userguide/auto-cluster-iam-role.html#tag-prop
data "aws_iam_policy_document" "auto_mode_tags" {
  statement {
    sid = "CreateClusterResources"
    actions = [
      "ec2:CreateSecurityGroup",
      "ec2:CreateSnapshot",
      "ec2:CreateVolume",
      "elasticloadbalancing:CreateListener",
      "elasticloadbalancing:CreateLoadBalancer",
      "elasticloadbalancing:CreateRule",
      "elasticloadbalancing:CreateTargetGroup",
    ]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/eks:eks-cluster-name"
      values   = ["$${aws:PrincipalTag/eks:eks-cluster-name}"]
    }
  }

  statement {
    sid = "ModifyTagsOnClusterResources"
    actions = [
      "ec2:CreateTags",
      "ec2:DeleteTags",
      "elasticloadbalancing:AddTags",
      "elasticloadbalancing:RemoveTags",
    ]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/eks:eks-cluster-name"
      values   = ["$${aws:PrincipalTag/eks:eks-cluster-name}"]
    }
  }
}

resource "aws_iam_policy" "auto_mode_tags" {
  name   = "${local.name}-auto-mode-tags"
  policy = data.aws_iam_policy_document.auto_mode_tags.json
}
