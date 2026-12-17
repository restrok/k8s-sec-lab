# Security Policy

## Scope & Usage
This repository is a local Kubernetes security and GitOps learning lab designed to run on an isolated `kind` cluster.
Do not deploy the sample manifests (`demo-app`, insecure HTTP ArgoCD flags, or local test JWT issuers) into production environments.

## Never Commit Secrets
Local cluster credentials (`.kubeconfig`), RSA private keys / test JWTs (`.secrets/`), and personal exercise files (`exercises/my-*.yaml`) are excluded via `.gitignore`.
GitHub Secret Scanning and Push Protection are enabled on this repository.

## Reporting Issues
If you notice an unintended misconfiguration or secret exposure in this lab, please open an issue or private security advisory via GitHub Security Advisories.
