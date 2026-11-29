# terraform

Terraform for the AWS deploy target. `eks/` is the only root module.

## Design

### Resources

`eks/` creates the following in `ap-northeast-1`:

- A VPC with 3 public and 3 private subnets, and a single NAT gateway
- An EKS cluster in [Auto Mode](https://docs.aws.amazon.com/eks/latest/userguide/automode.html) with the `general-purpose` and `system` node pools
- A managed node group `kubevirt-metal` of spot `.metal` instances for KubeVirt, kept at 0 nodes

### State

The S3 backend stores the state in the `tomokon-homelab-tfstate` bucket and locks it with the S3 native lockfile. The bucket cannot be managed by the state it holds, so create it by hand. See [Create the State Bucket](#create-the-state-bucket).

See [S3 backend](https://developer.hashicorp.com/terraform/language/backend/s3) for the lockfile and the required permissions.

### KubeVirt Metal Node

The `kubevirt-metal` node group carries the label and the `NoSchedule` taint `tomokon.net/kubevirt-metal=true`. `kustomize/overlays/eks/kubevirt/core` places virt-handler on these nodes. A VM must tolerate the taint too:

```yaml
spec:
  template:
    spec:
      tolerations:
        - key: tomokon.net/kubevirt-metal
          operator: Equal
          value: "true"
          effect: NoSchedule
```

An Auto Mode EBS volume cannot attach to this node. Use a `containerDisk` for the VM disk.

The module ignores later changes to `desired_size`, so the node count is changed with the AWS CLI. See [Scale the KubeVirt Metal Node](#scale-the-kubevirt-metal-node).

### Cost

Created resources are billed while they exist, even with no workload.

| Item | Approximate cost |
| --- | --- |
| EKS control plane | $0.10/h, about $73/month. See [Amazon EKS pricing](https://aws.amazon.com/eks/pricing/) |
| NAT gateway | about $45/month plus data processing. See [Amazon VPC pricing](https://aws.amazon.com/vpc/pricing/) |
| Auto Mode nodes | EC2 price plus the Auto Mode management fee |
| NLB, EBS volumes | billed per hour and per GB |
| `kubevirt-metal`, 1 node | $0.86 to $1.95/h on spot in November 2026 |

Scale `kubevirt-metal` back to 0 as soon as the VM work ends. Run [Teardown](#teardown) when the cluster is no longer needed.

## Operations

Run every command from the repository root.

### Prerequisites

- AWS CLI with credentials
- Terraform 1.10.0 or later, for the S3 native state lock
- kubectl

### Create the State Bucket

Run this once per AWS account:

```sh
aws s3api create-bucket \
  --bucket tomokon-homelab-tfstate \
  --region ap-northeast-1 \
  --create-bucket-configuration LocationConstraint=ap-northeast-1
aws s3api put-bucket-versioning \
  --bucket tomokon-homelab-tfstate \
  --versioning-configuration Status=Enabled
aws s3api put-public-access-block \
  --bucket tomokon-homelab-tfstate \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
```

### Create the Cluster

```sh
terraform -chdir=terraform/eks init
terraform -chdir=terraform/eks plan -out=tfplan
terraform -chdir=terraform/eks apply tfplan
```

Write the credentials to `~/.kube/config`. The command is also printed as the `kubeconfig_command` output:

```sh
aws eks update-kubeconfig --region ap-northeast-1 --name homelab
```

Then install ArgoCD as described in [README.md](../README.md#eks-cluster).

### Scale the KubeVirt Metal Node

The node group name has a random suffix, so look it up first:

```sh
aws eks list-nodegroups --cluster-name homelab --region ap-northeast-1

# Start one node
aws eks update-nodegroup-config --cluster-name homelab --region ap-northeast-1 \
  --nodegroup-name <nodegroup> --scaling-config minSize=0,maxSize=1,desiredSize=1

# Stop it
aws eks update-nodegroup-config --cluster-name homelab --region ap-northeast-1 \
  --nodegroup-name <nodegroup> --scaling-config minSize=0,maxSize=1,desiredSize=0
```

### Teardown

The NLB and the EBS volumes are created by the cluster, not by Terraform. `terraform destroy` fails on the VPC while they remain, and the volumes keep being billed. Remove them first:

1. Delete the Applications so that ArgoCD stops recreating resources. They have no resources finalizer, so the workloads keep running

   ```sh
   kubectl delete applications.argoproj.io --all -n argocd
   ```

2. Delete the Gateway and every PVC, then wait until the NLB and the volumes are gone

   ```sh
   kubectl delete gateway --all -A
   kubectl delete pvc --all -A
   ```

3. Destroy the cluster

   ```sh
   terraform -chdir=terraform/eks destroy
   ```
