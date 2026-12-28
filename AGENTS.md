# AGENTS.md

This file provides guidance to coding agents when working with code in this repository.

## Project Overview

Kubernetes cluster bootstrap automation for a homelab, with three deploy targets. Ansible provisions the bare-metal homelab nodes and initializes that cluster. Terraform creates the AWS EKS cluster. Terraform creates the Sakura Cloud nodes, and Ansible initializes their cluster as on the homelab. Kustomize + ArgoCD handle all post-bootstrap application deployments to every cluster via GitOps.

## Directory Layout

- `ansible/`: homelab and Sakura Cloud node provisioning and cluster initialization with kubeadm, one inventory per cluster under `inventories/`
- `terraform/github-actions/`: IAM roles for the Terraform CI
- `terraform/eks/`: EKS cluster, VPC and the KubeVirt metal node group
- `terraform/sakura/`: Sakura Cloud nodes, Networking Suite subnet, packet filters and the ingress GSLB
- `kustomize/base/`: manifests shared by every cluster
- `kustomize/overlays/<cluster>/`: cluster-only components and patches on top of `base/`, one directory per cluster
- `grafana/dashboards/`: Grafana dashboards, pulled by Grafana Git Sync

## Documentation

- [README.md](README.md): tech stack, bootstrap steps, lint and CI
- [ansible/README.md](ansible/README.md): inventory, roles and playbooks
- [terraform/README.md](terraform/README.md): EKS and Sakura Cloud state buckets, CI/CD and its credentials, cluster creation, metal node scaling and teardown
- [kustomize/README.md](kustomize/README.md): base/overlay layout, ArgoCD Application registry, component layout and Secrets
- `kustomize/base/<component>/README.md`: setup steps specific to one component
