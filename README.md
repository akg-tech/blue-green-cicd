# NovaCloud — Blue-Green CI/CD Pipeline for a Production Web App

An end-to-end, production-style **AWS Blue-Green CI/CD** implementation provisioned 100% with **Terraform**, featuring automated linting, security scanning (`bandit`), unit testing (`pytest`), S3 versioned artifacts, manual production approval, genuine **AWS CodeDeploy Blue-Green** traffic shifting on EC2 Auto Scaling Groups behind an **Application Load Balancer**, and **CloudWatch + EventBridge** observability.

---

## Architecture

![AWS Blue-Green CI/CD Architecture](architecture/architecture-diagram.png)

### Core Workflow
```text
GitHub (main)
   │  (AWS CodeConnections OAuth)
   ▼
AWS CodePipeline
   ├── 1. Source          ──► Pulls latest commit from akg-tech/blue-green-cicd (main)
   ├── 2. Build_and_Test  ──► AWS CodeBuild: flake8 + bandit SAST + pytest + bash -n
   ├── 3. Manual_Approval ──► Pauses pipeline & notifies operator via Amazon SNS email
   └── 4. Blue_Green_Deploy
           └── AWS CodeDeploy (BLUE_GREEN + COPY_AUTO_SCALING_GROUP)
                 ├── Clones Blue ASG -> launches Green ASG in Private Subnets
                 ├── Runs ApplicationStop -> AfterInstall -> ApplicationStart -> ValidateService (/health)
                 ├── Shifts ALB Target Group traffic to Green ONLY after healthy
                 ├── Keeps old Blue alive for 5 mins (termination_wait_time), then terminates
                 └── Auto-rolls back on DEPLOYMENT_FAILURE + EventBridge SNS alert
```

---

## Mandatory AWS Services Integrated

| # | AWS Service | Role in Architecture | Terraform File |
| :-: | :--- | :--- | :--- |
| 1 | **AWS CodePipeline** | 4-stage CI/CD orchestration (`Source`, `Build`, `Approval`, `Deploy`) | `terraform/cicd.tf` |
| 2 | **AWS CodeBuild** | Dependency install, `flake8`, `bandit` SAST, `pytest`, artifact zip | `terraform/cicd.tf`, `buildspec.yml` |
| 3 | **AWS CodeDeploy** | Genuine `BLUE_GREEN` deployment on EC2 ASGs (`WITH_TRAFFIC_CONTROL`) | `terraform/cicd.tf`, `appspec.yml` |
| 4 | **Amazon S3** | Versioned, AES256-encrypted artifact store + Terraform remote state | `terraform/cicd.tf`, `terraform/bootstrap/` |
| 5 | **Amazon EC2** | Private-subnet Amazon Linux 2023 servers running Python 3.12 + Gunicorn | `terraform/ec2.tf` |
| 6 | **EC2 Auto Scaling** | Multi-AZ Blue/Green ASGs with ELB health-replacement & CPU scaling | `terraform/autoscaling.tf` |
| 7 | **Application Load Balancer** | Public-facing HTTP `:80` ALB, `/health` target group checks, `30s` drain | `terraform/alb.tf` |
| 8 | **AWS IAM** | Least-privilege roles/policies for EC2, CodeBuild, CodeDeploy, CodePipeline | `terraform/iam.tf` |

---

## Repository Structure

```text
blue-green-cicd/
├── .github/workflows/
│   └── ci.yml                   # Automated CI parity (flake8, bandit, pytest, bash -n)
├── application/
│   ├── app.py                   # Flask app factory (/, /health, /api/info, IMDSv2)
│   ├── requirements.txt         # Runtime dependencies (Flask, gunicorn)
│   ├── requirements-dev.txt     # CI test & SAST dependencies (pytest, flake8, bandit)
│   ├── templates/index.html     # Version, instance ID, AZ, and health status UI
│   ├── static/style.css         # Blue (v1.0) vs Green (v2.0) visual themes
│   └── tests/
│       ├── conftest.py
│       └── test_app.py          # Automated pytest unit test suite
├── terraform/
│   ├── versions.tf              # Terraform >= 1.6, AWS provider ~> 5.0, partial S3 backend
│   ├── providers.tf             # AWS provider + mandatory resource tagging
│   ├── variables.tf             # Parameterized inputs & validation rules
│   ├── outputs.tf               # ALB URL, VPC/Subnets, CI/CD & CloudWatch outputs
│   ├── main.tf                  # Data sources (AZs, Account ID, AL2023 AMI)
│   ├── networking.tf            # Multi-AZ VPC, subnets, IGW, S3 VPCE ($0), NAT instance/GW
│   ├── security.tf              # Least-privilege Security Groups (zero SSH port 22)
│   ├── iam.tf                   # Scoped IAM roles & instance profile
│   ├── ec2.tf                   # Encrypted IMDSv2 Launch Template & Gunicorn systemd bootstrap
│   ├── alb.tf                   # Public ALB, Target Group (/health), HTTP listener
│   ├── autoscaling.tf           # Blue Auto Scaling Group & CPU target tracking policy
│   ├── cicd.tf                  # S3 artifacts, CodeConnections, SNS, CodeBuild, CodeDeploy, CodePipeline
│   ├── monitoring.tf            # CloudWatch Log Groups, Dashboard, 3 Alarms, EventBridge rule
│   ├── backend.hcl.example      # Example remote state config (copy to gitignored backend.hcl)
│   ├── environments/            # dev.tfvars & prod.tfvars
│   └── bootstrap/main.tf        # Remote state S3 bucket provisioning
├── scripts/
│   ├── stop_application.sh      # ApplicationStop hook
│   ├── install_dependencies.sh  # AfterInstall hook (venv, systemd, CloudWatch Agent)
│   ├── start_application.sh     # ApplicationStart hook
│   └── validate_application.sh  # ValidateService hook (/health HTTP 200 check)
├── architecture/
│   ├── generate_diagram.py
│   └── architecture-diagram.png
├── docs/
│   ├── well-architected-mapping.md
│   ├── rollback-strategy.md
│   ├── cost-estimate.md
│   └── demo-checklist.md
├── buildspec.yml
├── appspec.yml
├── .gitattributes               # Enforces LF line endings for Linux scripts/YAML
├── .gitignore
└── README.md
```

---

## Prerequisites
- Python `3.12+`, Git, Terraform `>= 1.6.0`, AWS CLI v2
- An AWS IAM user with MFA (never root credentials) configured locally via `aws configure`
- GitHub account (`akg-tech/blue-green-cicd`)

---

## Quick Start & Deployment Guide

### 1. Local Application & Test Verification
```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r application\requirements-dev.txt
python -m flake8 application\ --max-line-length=100
python -m bandit -r application\app.py
python -m pytest -v
python application\app.py
```
Open `http://127.0.0.1:5000` and `http://127.0.0.1:5000/health`.

### 2. Bootstrap Remote Terraform State
```powershell
cd terraform\bootstrap
terraform init
terraform apply -var="aws_region=ap-southeast-2"
```
Copy `tfstate_bucket_name` into `terraform/backend.hcl` (using `terraform/backend.hcl.example` as a template) and create `terraform/local.tfvars` with:
```hcl
alert_email = "your-email@example.com"
github_repo = "your-github-user/blue-green-cicd"
```

### 3. Provision Full AWS Infrastructure
```powershell
cd ..
terraform init -backend-config="backend.hcl"
terraform validate
terraform plan -var-file="environments\prod.tfvars" -var-file="local.tfvars" -out="tfplan"
terraform apply "tfplan"
```

### 4. One-Time Manual Authorizations
1. **GitHub CodeConnection:** In AWS Console → **Developer Tools → Connections**, open `novacloud-bg-prod-github` → **Update pending connection** → authorize GitHub App for `blue-green-cicd` → status becomes **Available**.
2. **SNS Subscriptions:** Confirm both approval and alert confirmation emails sent to your inbox.

### 5. Trigger Releases & Verify
- Push/merge code to `main` (`git push origin main`).
- Monitor **CodePipeline** → approve at `Manual_Approval` → inspect **CodeDeploy** Blue-Green cutover → verify via `terraform output alb_url`.

> **Note on AWS CodeBuild Quota Fallback (`enable_codebuild`):**  
> This AWS Organizations sandbox account (`ap-southeast-2`) enforces a `0` concurrent build limit (`L-9D07B6EF = 0`, AWS Support Case `179708010300204`). While pending approval, `terraform/environments/prod.tfvars` sets `enable_codebuild = false` so `.github/workflows/ci.yml` executes the exact `buildspec.yml` CI gates (`flake8`, `bandit`, `pytest`, `bash -n`) and AWS CodePipeline runs `Source` (S3) → `Manual_Approval` → `Blue_Green_Deploy`. Setting `enable_codebuild = true` re-enables the in-pipeline CodeBuild stage with zero code changes.

### Verified Live Execution Evidence
- **v1.0.0 Blue Release (`d-7QX3M1HBM`):** Deployed to private EC2 instance in `ap-southeast-2a` via AWS CodeDeploy Blue-Green.
- **v2.0.0 Green Cutover (`d-N2W49N91A` / `d-P6F2YDHBM`):** Zero-downtime Multi-AZ switch (`ap-southeast-2a` → `ap-southeast-2b`) serving Emerald Green Dashboard (`HTTP 200` continuously).
- **Controlled Failure & Auto-Rollback (`d-US2TZKGBM`):** `v3.0.0-broken` caught in `ValidateService` (`HTTP 503`, exit code `1`) before ALB traffic shift; production stayed 100% live on `v2.0.0`.
- **S3 Versioned Artifact Rollback:** Redeployed `v1.0.0` S3 revision (`d-7QX3M1HBM`) via CodeDeploy Blue-Green, visibly restoring the Blue `v1.0.0` UI.

---

## Branching Strategy
- `main` — Production release branch (triggers AWS CodePipeline automatically).
- `dev` — Integration branch tested locally before merging into `main`.
- `feature/*` — Short-lived feature branches (e.g., `feature/v2-dashboard`) merged via PR into `dev`/`main`.

---

## Cost & Cleanup
See [docs/cost-estimate.md](docs/cost-estimate.md) for full Free Tier vs. On-Demand pricing details. Always clean up after testing/demo:
```powershell
$asgs = aws autoscaling describe-auto-scaling-groups --query "AutoScalingGroups[?starts_with(AutoScalingGroupName, 'CodeDeploy_')].AutoScalingGroupName" --output text
foreach ($asg in ($asgs -split "\s+" | Where-Object { $_ })) {
  aws autoscaling delete-auto-scaling-group --auto-scaling-group-name $asg --force-delete
}
cd terraform
terraform destroy -var-file="environments\prod.tfvars" -var-file="local.tfvars"
```

---

## Additional Documentation
- [Well-Architected Framework Mapping](docs/well-architected-mapping.md)
- [Rollback Strategy & Limitations](docs/rollback-strategy.md)
- [AWS Cost Estimate & Cleanup](docs/cost-estimate.md)
- [Demo Recording Checklist & Viva Q&A](docs/demo-checklist.md)
