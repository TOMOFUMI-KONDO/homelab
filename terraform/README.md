# terraform

Terraform for the AWS and Sakura Cloud deploy targets, in three root modules. `eks/` and `github-actions/` are for AWS. `sakura/` is for Sakura Cloud and is described in [Sakura Cloud](#sakura-cloud).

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

## Sakura Cloud

`sakura/` creates the nodes of a kubeadm cluster that stands in for the homelab cluster. Ansible then bootstraps the cluster on them, as on the homelab nodes. See [README.md](../README.md#sakura-cloud-cluster).

### Sakura Cloud Resources

`sakura/` creates the following in the `is1a` zone:

| Resource | Purpose |
| --- | --- |
| Server `sakura-k8s-cp01`, 2 cores and 2 GB | Control plane |
| Servers `sakura-k8s-worker01` and `sakura-k8s-worker02`, 2 cores and 4 GB | Workers |
| A 40 GB SSD boot disk per server, Ubuntu 24.04 | OS |
| A 40 GB SSD disk per worker | Longhorn, mounted at `/var/lib/longhorn` by Ansible |
| A [Networking Suite][networking-suite] subnet group and subnet | Node-to-node traffic |
| A packet filter for the control plane and one for the workers | Inbound traffic on the shared segment NIC |
| A [GSLB](https://manual.sakura.ad.jp/cloud/appliance/gslb/index.html) | Ingress |

[networking-suite]: https://manual.sakura.ad.jp/cloud/network/networking-suite/about.html

### Network

Each node has 2 NICs:

- NIC 0 joins the shared segment and gets a global IP. It carries SSH, the API server for kubectl, the ingress and all internet traffic. A subnet cannot reach the internet, and only NIC 0 can join the shared segment. See [the Networking Suite FAQ](https://manual.sakura.ad.jp/cloud/network/networking-suite/faq.html)
- NIC 1 joins the Networking Suite subnet `10.10.0.0/24` and gets its IP from the subnet DHCP. It carries every node-to-node packet. Ansible passes its IP to kubelet as `--node-ip`, so the API server advertise address and the Cilium VXLAN tunnels use it. The nodes resolve `kube.sakura.tomokon.net` to the private IP of the control plane through `/etc/hosts`

The packet filters are stateless. They accept SSH, the API server on the control plane and port 443 on the workers only from `allowed_source_cidrs`, and accept replies to outbound connections through the ephemeral port range. A filter holds at most 30 rules, so `allowed_source_cidrs` takes at most 8 CIDRs.

### Ingress

The GSLB answers `*.sakura.tomokon.net` with the global IPs of the workers that pass a TCP health check on port 443. Envoy runs as a DaemonSet in the host network and listens on port 443 of each worker. The worker packet filter restricts who reaches it, since a GSLB has no source IP control of its own.

The GSLB health checks come from the ranges in `gslb_health_check_cidrs`. Sakura adds ranges over time, and a GSLB keeps the ranges current at its creation. When the GSLB is recreated, compare the list with the GSLB manual first.

### Sakura Cloud State

The S3 backend stores the state in the `tomokon-homelab-sakura-tfstate` bucket of [Sakura Object Storage](https://manual.sakura.ad.jp/cloud/objectstorage/about.html), which speaks the S3 API. The backend skips every check that calls an AWS-only API. The bucket cannot be managed by the state it holds, so create it by hand. See [Create the Sakura State Bucket](#create-the-sakura-state-bucket).

### Sakura Cloud CI/CD

Two workflows in `.github/workflows/` run `sakura/` on changes to `terraform/sakura/**` and to their own file. A pull request that changes the apply workflow also runs the plan, since its merge applies:

| Workflow | Event | Steps | GitHub Environment |
| --- | --- | --- | --- |
| `terraform-sakura-plan.yml` | Pull request | `plan` into the job summary | `sakura-plan` |
| `terraform-sakura-apply.yml` | Push to `main` | `apply -auto-approve` | `sakura-apply` |

Sakura Cloud has no GitHub OIDC federation, so each Environment holds keys as secrets:

| Secret | `sakura-plan` | `sakura-apply` |
| --- | --- | --- |
| `SAKURA_ACCESS_TOKEN`, `SAKURA_ACCESS_TOKEN_SECRET` | API key that only reads | API key that creates and deletes |
| `OBJECT_STORAGE_ACCESS_KEY_ID`, `OBJECT_STORAGE_SECRET_ACCESS_KEY` | Key that only reads the bucket | Key that reads and writes the bucket |

The `sakura-apply` Environment accepts deployments only from `main`, so a pull request cannot reach its secrets. The plan runs with `-lock=false`, since its key cannot write.

The workflows also read the `ALLOWED_SOURCE_CIDRS` repository secret and the `SAKURA_SSH_PUBLIC_KEY` repository variable.

> [!WARNING]
> Every merge that touches `terraform/sakura/` applies, even while the nodes are destroyed. The merge recreates them and the billing starts again. See [Sakura Cloud Cost](#sakura-cloud-cost).

### Sakura Cloud Cost

Monthly prices in the Ishikari zones, tax included. A server is billed only while it runs, and a disk until its deletion. See [the billing rules](https://manual.sakura.ad.jp/cloud/payment/server-charge.html).

| Item | Running | Servers stopped |
| --- | --- | --- |
| Control plane server | 3,300 JPY | 0 JPY |
| Worker servers | 9,240 JPY | 0 JPY |
| Boot disks | 4,620 JPY | 4,620 JPY |
| Longhorn disks | 3,080 JPY | 3,080 JPY |
| Networking Suite subnet and subnet group | 1,650 JPY | 1,650 JPY |
| GSLB | 550 JPY | 550 JPY |
| State bucket | 495 JPY | 495 JPY |
| Total | 22,935 JPY | 10,395 JPY |

### Sakura Cloud Operations

Run every command from the repository root.

#### Sakura Cloud Prerequisites

- A Sakura Cloud API key that creates and deletes resources, exported as `SAKURA_ACCESS_TOKEN` and `SAKURA_ACCESS_TOKEN_SECRET`
- The Object Storage key of the state bucket, exported as `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY`
- Terraform 1.17 or a later 1.x
- Ansible. See [ansible/README.md](../ansible/README.md)

#### Create the Sakura State Bucket

1. Create the `tomokon-homelab-sakura-tfstate` bucket on the Ishikari 1 site in the control panel
2. Create 2 permission settings on the bucket, one that only reads and one that reads and writes, and keep each access key

#### Set Up the Sakura Cloud CI

1. Create the `sakura-plan` and `sakura-apply` Environments, and allow only `main` to deploy to `sakura-apply`

   ```sh
   gh api --method PUT repos/{owner}/{repo}/environments/sakura-plan
   gh api --method PUT repos/{owner}/{repo}/environments/sakura-apply \
     -F 'deployment_branch_policy[protected_branches]=false' \
     -F 'deployment_branch_policy[custom_branch_policies]=true'
   gh api --method POST repos/{owner}/{repo}/environments/sakura-apply/deployment-branch-policies \
     -f name=main -f type=branch
   ```

2. Set the secrets of each Environment as listed in [Sakura Cloud CI/CD](#sakura-cloud-cicd)

   ```sh
   gh secret set <secret> --env <environment>
   ```

3. Set the SSH public key that Ansible logs in with

   ```sh
   gh variable set SAKURA_SSH_PUBLIC_KEY < ~/.ssh/<key>.pub
   ```

#### Create the Nodes

`terraform-sakura-apply.yml` creates the nodes when a change under `terraform/sakura/` reaches `main`. To apply from a local machine instead:

```sh
terraform -chdir=terraform/sakura init
terraform -chdir=terraform/sakura apply \
  -var='allowed_source_cidrs=["<cidr>", "<cidr>"]' \
  -var='ssh_public_key=<public key>'
```

Then bootstrap the cluster as described in [README.md](../README.md#sakura-cloud-cluster).

#### Stop and Start the Nodes

Stopping the servers keeps the cluster and cuts the server billing. See [Sakura Cloud Cost](#sakura-cloud-cost). Stop and start the servers in the control panel, the control plane last when stopping and first when starting.

#### Sakura Cloud Teardown

CI does not destroy, so run this locally. The state bucket stays, so delete it in the control panel once the nodes are gone for good:

```sh
terraform -chdir=terraform/sakura destroy
```

The next merge that touches `terraform/sakura/` creates the nodes again. See [Sakura Cloud CI/CD](#sakura-cloud-cicd).
