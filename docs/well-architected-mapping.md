# AWS Well-Architected Framework Mapping

Every infrastructure and pipeline decision in this project maps directly to the six pillars of the **AWS Well-Architected Framework**.

---

## 1. Operational Excellence
- **Infrastructure as Code (IaC):** 100% of AWS networking, security, compute, CI/CD, and monitoring is defined in modular Terraform files (`terraform/*.tf`), eliminating manual console drift and enabling repeatable `plan` / `apply` / `destroy`.
- **Remote State & Locking:** Terraform state is stored in an encrypted, versioned S3 bucket (`terraform/bootstrap/main.tf`) with native S3 state locking (`use_lockfile = true`).
- **Automated CI/CD & Quality Gates:** Pushing to `main` triggers CodePipeline (`Source` → `CodeBuild` → `Manual_Approval` → `CodeDeploy`). CodeBuild runs `flake8`, `bandit`, `pytest`, and `bash -n` before packaging versioned artifacts.
- **Observability:** CloudWatch Agent ships Gunicorn access/error logs and CodeDeploy agent logs to CloudWatch Log Groups; EventBridge alerts on pipeline/deployment failures.

## 2. Security
- **Network Isolation:** Application EC2 instances reside exclusively in **private subnets** (`10.0.11.0/24`, `10.0.12.0/24`) with no public IP addresses.
- **Zero-SSH Posture:** Inbound port `22` is not opened anywhere. Instance administration uses **AWS Systems Manager (SSM) Session Manager** via IAM (`AmazonSSMManagedInstanceCore`).
- **Security Group Chaining:** `app-ec2-sg` accepts inbound port `5000` *only* from `alb-sg` (referenced Security Group ID, not open CIDRs).
- **Least-Privilege IAM:** Separate IAM roles for EC2, CodeBuild, CodeDeploy, and CodePipeline, scoped to specific buckets, pipelines, and `iam:PassRole` targets. No root user or hardcoded AWS access keys in code.
- **Data Encryption & Secrets Hygiene:** S3 artifact and Terraform state buckets enforce AES256 server-side encryption and block all public access; EBS root volumes are encrypted at rest; IMDSv2 (`http_tokens = "required"`) is enforced on all EC2 instances; personal variables live in gitignored `local.tfvars` and `backend.hcl`.
- **DevSecOps SAST:** `bandit` static security scanning runs automatically in CodeBuild on every commit.

## 3. Reliability
- **Multi-AZ Architecture:** Public subnets (`10.0.1.0/24`, `10.0.2.0/24`) and private subnets span two Availability Zones (`ap-southeast-2a`, `ap-southeast-2b`).
- **Blue-Green Zero-Downtime Cutover:** CodeDeploy (`BLUE_GREEN` + `COPY_AUTO_SCALING_GROUP`) launches and validates the Green fleet via `ValidateService` (`/health`) *before* registering Green instances with the ALB Target Group and draining Blue (`deregistration_delay = 30s`).
- **Self-Healing:** Auto Scaling Group uses `health_check_type = "ELB"` so failed instances are replaced automatically.
- **Automatic Rollback & Failure Alerts:** CodeDeploy enables `auto_rollback_configuration` (`DEPLOYMENT_FAILURE`), while CloudWatch Alarms (`UnHealthyHostCount`, `HTTPCode_Target_5XX_Count`) and EventBridge notify operators via SNS.

## 4. Performance Efficiency
- **WSGI Production Server:** Flask runs behind multi-worker **Gunicorn** managed by `systemd`, rather than Flask's single-threaded dev server.
- **Lightweight Health Checks:** `/health` responds in sub-millisecond time without calling EC2 IMDSv2, while `/` and `/api/info` cache IMDSv2 metadata with `@lru_cache(maxsize=1)`.
- **Private S3 Backbone Access:** The S3 Gateway VPC Endpoint routes artifact downloads over AWS's private network instead of traversing NAT.

## 5. Cost Optimization
- **Free-Tier-Aligned Compute:** `t3.micro` instances for application and NAT (`750 hrs/mo` Free Tier eligible), `BUILD_GENERAL1_SMALL` (100 free build mins/mo), CodePipeline V1 (1 free active pipeline/mo), CodeDeploy EC2 (`$0.00`), 3 CloudWatch Alarms (`$0.00` within 10 free/mo), 1 Dashboard (`$0.00` within 3 free/mo).
- **NAT Gateway Cost Avoidance:** Uses a Free-Tier `t3.micro` NAT instance (`nat_mode = "instance"`) instead of a Managed NAT Gateway (`~$32.85/mo`), while keeping `nat_mode = "gateway"` selectable via a variable.
- **Log Retention & Cleanup:** CloudWatch Log Groups expire after `7` days; all resources carry consistent `default_tags`; complete teardown is automated via `terraform destroy`.

## 6. Sustainability
- **Minimal Idle Footprint:** Green instances are spun up only during deployments, and the superseded Blue fleet automatically terminates after `termination_wait_time_in_minutes = 5`.
- **Right-Sized Resources:** Uses single-instance baseline (`desired_capacity = 1`, scale-out up to `3` on CPU > 70%) and `gp3` 10 GB EBS volumes.
