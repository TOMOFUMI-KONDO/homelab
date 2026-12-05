output "cluster_name" {
  description = "Name of the EKS cluster"
  value       = module.eks.cluster_name
}

output "kubeconfig_command" {
  description = "Command that writes the cluster credentials to ~/.kube/config"
  value       = "aws eks update-kubeconfig --region ${local.region} --name ${module.eks.cluster_name} --role-arn ${aws_iam_role.cluster_admin.arn}"
}
