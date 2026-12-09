# terraform

Terraform for the AWS deploy target, in two root modules.

## Design

### Resources

`eks/` creates the following in `ap-northeast-1`:

- A VPC with 3 public and 3 private subnets, and a single NAT gateway
- An EKS cluster in [Auto Mode](https://docs.aws.amazon.com/eks/latest/userguide/automode.html) with the `general-purpose` and `system` node pools
- A managed node group `kubevirt-metal` of spot `.metal` instances for KubeVirt, kept at 0 nodes

`github-actions/` creates the IAM roles that CI uses. See [CI IAM Roles](#ci-iam-roles).

### State

The S3 backend stores the state in the `tomokon-homelab-tfstate` bucket and locks it with the S3 native lockfile. The bucket cannot be managed by the state it holds, so create it by hand. See [Create the State Bucket](#create-the-state-bucket).

See [S3 backend](https://developer.hashicorp.com/terraform/language/backend/s3) for the lockfile and the required permissions.

### CI/CD

Two workflows in `.github/workflows/` run `eks/` on changes to `terraform/eks/**` and to their own file. A pull request that changes the apply workflow also runs the plan, since its merge applies:

| Workflow | Event | Steps | IAM role |
| --- | --- | --- | --- |
| `terraform-plan.yml` | Pull request | `fmt -check`, `validate`, `plan` into the job summary | `homelab-terraform-plan` |
| `terraform-apply.yml` | Push to `main` | `apply -auto-approve` | `homelab-terraform-apply` |

The plan role can only read the `eks/` state and resources, so the plan runs with `-lock=false`. See [CI IAM Roles](#ci-iam-roles).

> [!WARNING]
> Every merge that touches `terraform/eks/` applies, even while the cluster is torn down. The merge recreates the cluster and the billing starts again. See [Cost](#cost).

### CI IAM Roles

`github-actions/` creates the `homelab-terraform-plan` and `homelab-terraform-apply` roles and the `homelab-eks-boundary` [permissions boundary](https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies_boundaries.html). It holds them in a state of its own and is applied manually by an AWS account administrator. In the `eks/` state, a teardown would destroy the roles, and the apply role could rewrite its own trust policy. See [Create the GitHub Actions Roles](#create-the-github-actions-roles).

The workflows assume the roles through [GitHub OIDC](https://docs.github.com/en/actions/how-tos/secure-your-work/security-harden-deployments/oidc-in-aws). The trust policy pins each role to one event, so a pull request cannot assume the apply role. The plan role can only read the `eks/` state and resources. The apply role can also write them.

The policies grant only the actions that `eks/` needs, and narrow their resources where that restricts anything.

> [!IMPORTANT]
> A change in `eks/` that adds a resource type needs a matching change in `github-actions/`.

`eks/` sets the boundary on every IAM role it creates. The apply role can create, change and delete only roles under this boundary, and cannot change the boundary itself. It cannot give itself more permissions, and a role it creates cannot use more than the services that the EKS managed policies need.

### Cluster Access

`eks/` creates the `homelab-cluster-admin` IAM role and grants it `AmazonEKSClusterAdminPolicy` through an [access entry](https://docs.aws.amazon.com/eks/latest/userguide/access-entries.html). Any principal in the account that is allowed `sts:AssumeRole` on the role can assume it. The module's creator admin entry stays off. The apply role uses only the AWS API and needs no cluster access, and the entry would follow whichever identity runs `apply`.

The public endpoint accepts only the `allowed_source_cidrs` variable. The CIDRs stay out of Git, so CI reads them from the `ALLOWED_SOURCE_CIDRS` repository secret, and the variable is sensitive so that the plan in the job summary hides them. See [Update the Allowed Source CIDRs](#update-the-allowed-source-cidrs).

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

While the node group has 0 nodes, the KubeVirt CR stays in the `Deploying` phase. See [kubevirt](../kustomize/base/kubevirt/README.md#kubevirt-phase-on-eks).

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
- Terraform 1.17 or a later 1.x
- kubectl
- jq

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

### Create the GitHub Actions Roles

1. Create the OIDC provider if the account has none for `token.actions.githubusercontent.com`

   ```sh
   aws iam create-open-id-connect-provider \
     --url https://token.actions.githubusercontent.com \
     --client-id-list sts.amazonaws.com
   ```

2. Create the roles and the permissions boundary. `eks/` cannot create its roles before the boundary exists, so run this before [Create the Cluster](#create-the-cluster)

   ```sh
   terraform -chdir=terraform/github-actions init
   terraform -chdir=terraform/github-actions apply
   ```

3. Set the account ID as a repository variable. The workflow builds the role ARNs from it

   ```sh
   gh variable set AWS_ACCOUNT_ID --body "$(aws sts get-caller-identity --query Account --output text)"
   ```

### Create the Cluster

Store the allowed source CIDRs as a repository secret first:

```sh
gh secret set ALLOWED_SOURCE_CIDRS --body '["<cidr>", "<cidr>"]'
```

`terraform-apply.yml` creates the cluster when a change under `terraform/eks/` reaches `main`. To apply from a local machine instead:

```sh
terraform -chdir=terraform/eks init
terraform -chdir=terraform/eks apply -var='allowed_source_cidrs=["<cidr>", "<cidr>"]'
```

Write the credentials to `~/.kube/config`. kubectl assumes `homelab-cluster-admin`, so the AWS CLI identity needs `sts:AssumeRole` on it. See [Cluster Access](#cluster-access). The command is also printed as the `kubeconfig_command` output:

```sh
account_id=$(aws sts get-caller-identity --query Account --output text)
aws eks update-kubeconfig --region ap-northeast-1 --name homelab \
  --role-arn "arn:aws:iam::$account_id:role/homelab-cluster-admin"
```

Then install ArgoCD as described in [README.md](../README.md#eks-cluster).

### Update the Allowed Source CIDRs

kubectl cannot reach the cluster from a source outside the list. Update the secret, so that the next CI apply keeps the new list, and apply locally:

```sh
gh secret set ALLOWED_SOURCE_CIDRS --body '["<cidr>", "<cidr>"]'
terraform -chdir=terraform/eks apply -var='allowed_source_cidrs=["<cidr>", "<cidr>"]'
```

The NLB takes the same list. Patch it as described in [README.md](../README.md#eks-cluster).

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

2. Delete the Gateway, then wait until the NLB is gone

   ```sh
   kubectl delete gateway --all -A
   ```

3. Delete the VictoriaMetrics custom resources while vm-operator still runs. vm-operator puts its finalizer on the Deployments it creates and removes it only when their custom resource is deleted, so the Deployments get stuck if vm-operator is gone first

   ```sh
   kubectl delete "$(kubectl api-resources --api-group=operator.victoriametrics.com -o name | paste -sd, -)" --all -A
   ```

4. Delete the workload controllers with their Pods. A StatefulSet recreates a deleted PVC for its Pending Pod, and an operator can do the same, so they must be gone before the PVCs

   ```sh
   kubectl delete deployments,statefulsets,daemonsets,cronjobs,jobs,replicasets,replicationcontrollers --all -A --cascade=foreground
   ```

5. Delete the Pods that still mount a PVC, such as Pods owned by a custom resource. A PVC in use by a Pod stays `Terminating` until the Pod is gone, by the [storage object in use protection](https://kubernetes.io/docs/concepts/storage/persistent-volumes/#storage-object-in-use-protection)

   ```sh
   kubectl get pods -A -o json \
     | jq -r '.items[] | select(any(.spec.volumes[]?; .persistentVolumeClaim)) | "\(.metadata.namespace) \(.metadata.name)"' \
     | while read -r ns name; do kubectl delete pod -n "$ns" "$name" --ignore-not-found; done
   ```

6. Delete every PVC, then wait until the volumes are gone

   ```sh
   kubectl delete pvc --all -A
   ```

7. Destroy the cluster. CI does not destroy, so run this locally

   ```sh
   terraform -chdir=terraform/eks destroy
   ```

The next merge that touches `terraform/eks/` creates the cluster again. See [CI/CD](#cicd).
