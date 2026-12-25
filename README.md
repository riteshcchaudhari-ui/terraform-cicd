# Node.js on AWS ECS Fargate with Terraform and GitHub Actions

A containerized Node.js (Express + TypeScript) app deployed to AWS ECS Fargate, with separate staging and production environments, keyless CI/CD, manual production approval and automatic rollback.

## Architecture

Each environment (`staging`, `prod`) is a separate copy of this stack, created with Terraform workspaces.

```mermaid
flowchart LR
    U[User] -->|HTTP 80| ALB[Application Load Balancer]
    subgraph VPC["VPC 10.0.0.0/16, two public subnets"]
        ALB -->|port 8000| T[ECS Fargate tasks]
    end
    ECR[(ECR)] -->|image| T
    T -->|logs| CW[CloudWatch Logs]
    GH[GitHub Actions] -->|OIDC role| AWS[AWS APIs]
    AWS --> ECR
    AWS --> T
```

- The tasks accept inbound traffic only from the ALB security group.
- Tasks have public IPs so that no NAT Gateway is needed.

## Pipeline

```mermaid
flowchart TD
    P[Push to main] --> A[Lint, test, build]
    A --> B[Build image, push to staging ECR]
    B --> C[Deploy to staging]
    C -->|healthy| D{Manual approval}
    C -->|not healthy in 5 min| R1[Restore previous task definition]
    D -->|approved| E[Copy same image to prod ECR, deploy]
    E -->|not healthy in 5 min| R2[Restore previous task definition]
```

Pull requests run only the `test` job. Lint and test run only if `package.json` defines those scripts.

## How it works, in screenshots

**1. Push to `main`.** GitHub Actions runs `test`, then `build`, then `staging`, then `production`.

<img width="1920" height="690" alt="pipeline-run" src="https://github.com/user-attachments/assets/de76610f-ebc8-4b1b-a844-e6a2b19c2222" />


**2. Approve production.** After staging succeeds, the run waits for approval. Once approved, the production deploy starts.

<img width="1900" height="770" alt="production-approved" src="https://github.com/user-attachments/assets/190b2d0d-04ff-4741-a3d5-d95e86849386" />


**3. Healthy application.** The root URL and `/health` both respond on the load balancer.

<img width="1100" height="142" alt="app-root" src="https://github.com/user-attachments/assets/ada0bb5a-e521-4db7-a213-7fa16da1f7b5" />


<img width="1100" height="142" alt="app-health" src="https://github.com/user-attachments/assets/71140dd7-9e92-4bd2-ab1f-64c485ecc9af" />

**4. Broken application.** This is `/health` when the code throws an error. The pipeline can only catch this before production if the ALB health check path is `/health`.

<img width="1100" height="287" alt="health-error" src="https://github.com/user-attachments/assets/88562953-6aab-439d-a20d-4328de6f51ea" />


## Repository layout

```
.github/workflows/   pipeline.yml, deploy.yml
bootstrap/           GitHub OIDC provider and deploy role (apply once)
terraform/           VPC, security groups, ALB, ECS, ECR, IAM, logs
src/                 application code
Dockerfile           multi-stage build
docker-compose.yml   local run
```

## Run locally at root directory

```bash
docker build -t node-app .
docker run -it -p 8000:8000 node-app
curl -i http://localhost:8000/health
```

## Deploy from scratch

Requirements: Git, Node 24, Docker, AWS CLI (configured for `ap-south-1`) and Terraform.

### 1. Create the infrastructure

```bash
cd terraform
terraform init
terraform workspace new staging
terraform apply
terraform workspace new prod
terraform apply
cd ..
```

ECS tasks fail until the first pipeline run pushes an image. This is expected.

### 2. Create the GitHub deploy role

```bash
terraform -chdir=bootstrap init
terraform -chdir=bootstrap apply -var='sub_prefix=repo:OWNER@OWNER_ID/REPO@REPO_ID'
```

Repositories use `repo:OWNER/REPO`, unless they were renamed, transferred or opted in to the new format.

### 3. Configure GitHub

| Setting | Value |
|---|---|
| Actions variable `AWS_ROLE_ARN` | `role_arn` output from step 2 |
| Environment `staging` | no protection rules |
| Environment `production` | Required reviewers on, Prevent self-review off (allows self-approval) |

### 4. Deploy

```bash
git push origin main
```

Approve the production job under **Actions → Review deployments**. Get the URL of the selected environment with:

```bash
terraform -chdir=terraform workspace select staging
terraform -chdir=terraform output -raw app_url
```

## Environments

| | staging | prod |
|---|---|---|
| Tasks | 1 | 2 |
| Task size | 0.25 vCPU, 0.5 GB | 0.25 vCPU, 0.5 GB |

## Rollback

The ALB checks `GET /health` and expects `200`. If a new deployment is not complete within 5 minutes, the pipeline switches the service back to the task definition that was running before, then fails the job. Restoring takes a few more minutes. The ECS deployment circuit breaker is also enabled.

The previous version is not re-checked. If it was already unhealthy, rollback will not recover the service.

**To test it:** confirm `/health` returns `200`, push one commit that makes it return `500`, check that the staging job fails and production is skipped, then run `git revert --no-edit HEAD && git push`.

## Runbook

| Symptom | Likely cause | Action |
|---|---|---|
| `Not authorized to perform sts:AssumeRoleWithWebIdentity` | Trust policy subject or role ARN is wrong | Check `sub_prefix` and `AWS_ROLE_ARN` |
| `repository ... does not exist` | That workspace was not applied | Select the workspace and run `terraform apply` |
| ALB returns `503` | No healthy tasks | Check ECS service events and CloudWatch logs |
| `/health` returns `500` | Application error | Revert the bad commit and push |
| `CannotPullContainerError` | Image tag missing | Check the tag in ECR |
| `Error acquiring the state lock` | Another Terraform process is running or paused | Stop that process, then retry |

Logs:

```bash
aws logs tail /ecs/ritesh-node-app-staging --follow --region ap-south-1
```
## Cleanup

Delete the images in the prod ECR repository first, then:

```bash
cd terraform
terraform workspace select staging && terraform destroy
terraform workspace select prod && terraform destroy
cd ../bootstrap && terraform destroy
```



