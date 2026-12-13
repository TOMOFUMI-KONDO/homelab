# kubevirt

Runs VMs on Kubernetes. `core/` installs the KubeVirt operator and the KubeVirt CR from the upstream release manifests.

## KubeVirt Phase on EKS

On EKS, the KubeVirt CR stays in the `Deploying` phase with `Available=False` while the `kubevirt-metal` node group has 0 nodes. This is expected.

virt-handler runs only on the metal nodes, so its DaemonSet schedules 0 pods. virt-operator treats a DaemonSet with 0 scheduled pods as not ready, and so it never marks KubeVirt available. See [readycheck.go](https://github.com/kubevirt/kubevirt/blob/v1.10.0/pkg/virt-operator/util/readycheck.go#L43-L48).

virt-operator, virt-api and virt-controller still run on the Auto Mode nodes, and the `kubevirt-core` Application stays `Healthy`.

The phase turns `Deployed` once a metal node joins and virt-handler becomes ready. If it does not, investigate. See [Scale the KubeVirt Metal Node](../../../terraform/README.md#scale-the-kubevirt-metal-node).
