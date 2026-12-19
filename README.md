# Online Exam Portal: Jenkins → Terraform → EKS

**One Jenkins pipeline that builds a three-app exam platform (admin UI, student UI, Node.js API), provisions an Amazon EKS cluster with Terraform, and deploys the platform plus MongoDB to Kubernetes, with human approval gates before any infrastructure change.**

[![CI](https://github.com/samiselim/online-exam-portal-jenkins-eks/actions/workflows/ci.yml/badge.svg)](https://github.com/samiselim/online-exam-portal-jenkins-eks/actions/workflows/ci.yml)
![License: MIT](https://img.shields.io/badge/license-MIT-blue)

```mermaid
flowchart LR
    subgraph JS["Jenkins server (Terraform: Jenkins_Server/)"]
        direction TB
        b["1. docker-compose build<br/>tag + push 3 images"] --> g1{{approve}}
        g1 --> i["2. terraform init / plan"] --> g2{{approve}}
        g2 --> a["3. terraform apply or destroy<br/>(chosen at run time)"]
        a --> k["4. update kubeconfig"] --> d["5. kubectl apply manifests"]
    end
    lib[(jenkins-shared-lib<br/>dockerLogin)] -.-> b
    b --> hub[(Docker Hub)]
    a --> eks
    subgraph eks["Amazon EKS (Terraform: EKS_Cluster/)"]
        be[backend API] --> mongo[(MongoDB + PVC)]
        fe[admin frontend] --> be
        ufe[student frontend] --> be
        me[mongo-express]
    end
    hub -.pull.-> eks
```

![Validation demo](docs/demo.gif)

## Problem

Turning a multi-service app into a running cluster usually takes a page of manual steps: build images, create the cluster, configure `kubectl`, apply manifests in the right order. This pipeline turns those steps into one repeatable job, but keeps a human in the loop before anything is created or destroyed in AWS.

## Architecture

| Part | Location | Details |
|---|---|---|
| Application | [`online-exam-portal/`](online-exam-portal) | Node.js/Express API (`backend/`, with tests), admin React UI (`frontend/`), student React UI (`user-portal-frontend/`), MongoDB; `docker-compose.yaml` builds all images |
| CI server | [`Jenkins_Server/`](Jenkins_Server) | Terraform (VPC, security group, EC2 via `terraform-aws-modules`) + `jenkins-install.sh` user data |
| Cluster | [`EKS_Cluster/`](EKS_Cluster) | Terraform: VPC module + EKS module (`~> 20.0`) |
| Kubernetes | [`EKS_Cluster/K8s_ConfigurationFiles/`](EKS_Cluster/K8s_ConfigurationFiles) | Deployments + Services for backend, both frontends, MongoDB (with PVC) and mongo-express |
| Pipeline | [`Jenkinsfile`](Jenkinsfile) | Loads my (private) Jenkins shared library at runtime (`dockerLogin`), then runs 6 stages with `input` approvals |

## Tech stack

Jenkins (declarative pipeline + shared library) · Docker / Docker Compose · Docker Hub · Terraform (`terraform-aws-modules` vpc / eks / security-group / ec2-instance) · Amazon EKS · Kubernetes · MongoDB · Node.js / Express · React

## How it works

1. **Build:** Jenkins logs in to Docker Hub through the shared library, asks for an image tag, builds all three images with Compose and pushes them.
2. **Approve → plan:** after a manual approval, Terraform initialises and plans the EKS stack.
3. **Approve → apply/destroy:** the operator chooses `apply` or `destroy` and Terraform runs it.
4. **Connect + deploy:** Jenkins updates its kubeconfig for the new cluster and applies the manifests (MongoDB, mongo-express, backend, both frontends, PVC).

## Quickstart

**Validate locally (verified):**

```bash
git clone https://github.com/samiselim/online-exam-portal-jenkins-eks && cd online-exam-portal-jenkins-eks
terraform -chdir=Jenkins_Server init -backend=false && terraform -chdir=Jenkins_Server validate
terraform -chdir=EKS_Cluster init -backend=false && terraform -chdir=EKS_Cluster validate
kubeconform -summary -strict EKS_Cluster/K8s_ConfigurationFiles/
```

**Run the pipeline** (needs AWS + Docker Hub accounts; untested in this refresh):

1. `cd Jenkins_Server && terraform apply` to create the Jenkins host.
2. In Jenkins, add the credentials `aws_access_key_id`, `aws_access_secret_key`, `sami_docker_hub_credentials` and `sami_githubAcess` (for the shared library), then create a pipeline job from this repo.
3. Set `config_context` in `EKS_Cluster/provider.tf` to your account's cluster ARN.

<!-- TODO(sami): the manifests use local image names (backend-app:1.0 …) while the pipeline pushes samiselim/online-exam-portal-*:<tag>. Confirm how images were referenced on EKS. -->
<!-- TODO(sami): confirm the origin of the exam-portal application code (yours, or an open-source app you containerised). -->

## Engineering decisions

- **Approval gates around Terraform:** `plan` output is reviewed before `apply`, and `destroy` is an explicit choice, not a separate script someone might run by mistake.
- **Shared library for cross-project steps:** Docker login lives in one versioned library instead of being copy-pasted into every Jenkinsfile.
- **Community Terraform modules, version-pinned:** battle-tested VPC/EKS/EC2 building blocks. Pins keep old code working as the modules and AWS provider move on (unpinned, this repo stopped validating once VPC module 6.x and AWS provider 6.x shipped).
- **Compose for builds, Kubernetes for runtime:** the same `docker-compose.yaml` developers use locally is what CI builds from.

## What I'd improve next

- Replace static AWS keys in Jenkins with an instance role, and remote Terraform state with locking.
- Tag images with the Git SHA automatically instead of a manual input, and template the manifests (Helm/Kustomize) so they pick that tag up.
- Move Mongo credentials into a Kubernetes Secret, and add readiness/liveness probes and resource limits.
- Expose the frontends with an Ingress (AWS Load Balancer Controller) instead of ClusterIP-only Services.

## License

[MIT](LICENSE)
