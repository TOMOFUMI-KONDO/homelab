# AGENTS.md

This file provides guidance to coding agents when working with code in this repository.

## Project Overview

Kubernetes cluster bootstrap automation for a homelab. Ansible provisions bare-metal nodes and initializes the cluster. Kustomize + ArgoCD handle all post-bootstrap application deployments via GitOps.

## Directory Layout

- `ansible/`: node provisioning and cluster initialization with kubeadm
- `kustomize/`: manifests for every post-bootstrap component, each registered as an ArgoCD Application
- `grafana/dashboards/`: Grafana dashboards, pulled by Grafana Git Sync

## Documentation

- [README.md](README.md): tech stack, bootstrap steps, lint and CI
- [ansible/README.md](ansible/README.md): inventory, roles and playbooks
- [kustomize/README.md](kustomize/README.md): ArgoCD Application registry, component layout and Secrets
- `kustomize/<component>/README.md`: setup steps specific to one component
