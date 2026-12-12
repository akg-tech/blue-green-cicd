# Live Demonstration, Recording Checklist & Viva Preparation

## Part A: Video Recording & Live Demo Checklist

Use OBS Studio, Windows Game Bar (`Win + Alt + R`), or Loom at 1080p to record these 5 scenes cleanly:

### Scene 1 — Infrastructure & Code Walkthrough (~1 min)
- [ ] Show GitHub repo (`akg-tech/blue-green-cicd`) branches (`main`, `dev`) and folder layout (`application/`, `terraform/`, `scripts/`, `buildspec.yml`, `appspec.yml`).
- [ ] Show AWS Console → **VPC** (`novacloud-bg-prod-vpc`), **ALB**, **Target Group** (`/health` = Healthy), and **EC2** (private app instance with no public IP).
- [ ] Show live **v1.0.0** in browser (`http://<alb_dns_name>`) displaying Blue theme, `v1.0.0`, `"Welcome to NovaCloud — Original Release"`, and EC2 Instance ID / AZ.

### Scene 2 — Automated v2.0.0 Release & Manual Approval (~2 mins)
- [ ] In VS Code, switch to `feature/v2-dashboard`, update `APP_VERSION = "2.0.0"`, `APP_THEME = "green"`, `RELEASE_TITLE = "Welcome to NovaCloud — New Dashboard Released"`, update tests, commit, merge to `main`, and `git push origin main`.
- [ ] Show **CodePipeline** (`novacloud-bg-prod-pipeline`) automatically triggering `Source` → `Build_and_Test`.
- [ ] Open **CodeBuild** build logs showing `flake8`, `bandit` (`0` issues), and `pytest` (`4 passed`).
- [ ] Show **S3** versioned artifact created in `novacloud-bg-prod-artifacts-...`.
- [ ] Show pipeline paused at **`Manual_Approval`** + Gmail SNS approval email → click **Review → Approve**.

### Scene 3 — Zero-Downtime Blue-Green Cutover (~2 mins)
- [ ] Open **CodeDeploy** deployment details showing Steps 1–4 (`COPY_AUTO_SCALING_GROUP` → `ValidateService` → Reroute ALB traffic → Terminate Blue after 5m).
- [ ] In PowerShell, run continuous health polling during cutover:
  ```powershell
  $url = "http://<YOUR_ALB_DNS>/api/info"
  while ($true) {
    $r = Invoke-RestMethod $url
    Write-Host "$(Get-Date -Format 'HH:mm:ss') | HTTP 200 | v$($r.version) | Host=$($r.instance_id) | AZ=$($r.availability_zone)"
    Start-Sleep -Seconds 2
  }
  ```
- [ ] Show zero failed requests while `version` switches from `1.0.0` (old `instance_id`) → `2.0.0` (new Green `instance_id`).
- [ ] Refresh browser to show the **Green `v2.0.0` UI**.

### Scene 4 — Controlled Failure & Automatic Rollback (~2 mins)
- [ ] Push a controlled `v3.0.0-broken` release whose `/health` endpoint fails runtime validation on EC2 (`ValidateService` exits `1`).
- [ ] Show **CodeDeploy** catching the failure in `ValidateService` **before shifting ALB traffic**, triggering **Automatic Rollback** (`DEPLOYMENT_FAILURE`), and keeping **`v2.0.0` live in browser** with zero downtime.
- [ ] Show the **EventBridge → SNS failure alert email** in Gmail and **CloudWatch Dashboard** (`novacloud-bg-prod-observability`) + Alarms.
- [ ] Revert/restore clean state (`git revert`) and re-verify browser returns HTTP 200 cleanly.

### Scene 5 — Cost Hygiene & Teardown (~30 secs)
- [ ] Show resource tags (`Project`, `Environment`, `ManagedBy`, `Owner`) and `terraform destroy` cleanup.

---

## Part B: Top 12 Viva Questions & Answers

1. **Why Blue-Green instead of Rolling or In-Place deployment?**
   - In-place updates stop the running app, causing downtime. Rolling updates briefly mix v1 and v2 instances behind the ALB. Blue-Green runs v2 in a completely isolated parallel fleet, validates `/health` before any user sees it, and keeps v1 warm for fast rollback.
2. **How does AWS CodeDeploy Blue-Green differ for EC2 vs. ECS?**
   - ECS swaps two separate Target Groups (`target_group_pair_info`) using production and test listeners. For EC2 Auto Scaling Groups, CodeDeploy uses `COPY_AUTO_SCALING_GROUP` with `target_group_info`: it clones the Blue ASG, runs `appspec.yml` hooks on Green, registers Green into the ALB target group, verifies health, and deregisters Blue.
3. **Why are EC2 instances in private subnets with no SSH port 22?**
   - Minimizes attack surface: users can only reach the internet-facing ALB (`:80`), and EC2 only accepts port `5000` from `alb-sg`. Admins connect via AWS SSM Session Manager (`AmazonSSMManagedInstanceCore`) with IAM auditing and no SSH keys.
4. **How do private EC2 instances download S3 artifacts and packages without public IPs?**
   - S3 artifacts travel privately over the **$0 S3 Gateway VPC Endpoint**, while OS/pip downloads route through the public-subnet **Free-Tier `t3.micro` NAT instance** (`nat_mode = "instance"`, `nftables`, `source_dest_check = false`).
5. **Why did you use a NAT Instance instead of a NAT Gateway?**
   - A Managed NAT Gateway costs ~\$33–\$43/month and is excluded from Free Tier. A `t3.micro` NAT instance fits within the 750-hour Free Tier while still supporting private subnets, and `nat_mode = "gateway"` remains a 1-line Terraform toggle.
6. **How did you prevent Terraform state drift with CodeDeploy `COPY_AUTO_SCALING_GROUP`?**
   - CodeDeploy creates new `CodeDeploy_*` ASGs outside Terraform. Using `lifecycle { ignore_changes = [autoscaling_groups] }` on the Deployment Group and `ignore_changes = [desired_capacity, target_group_arns]` on the Blue ASG avoids drift during subsequent `terraform apply` runs.
7. **What happens in `buildspec.yml` vs `appspec.yml`?**
   - `buildspec.yml` drives **CodeBuild** (CI): installs deps, runs `flake8`, `bandit` SAST scan, `pytest`, checks Bash syntax (`bash -n`), and zips the bundle. `appspec.yml` drives **CodeDeploy** (CD): copies files to `/opt/novacloud-app` and runs `ApplicationStop`, `AfterInstall`, `ApplicationStart`, and `ValidateService`.
8. **What happens if `ValidateService` fails in `v3.0.0-broken`?**
   - `scripts/validate_application.sh` exits `1`, CodeDeploy aborts before `AllowTraffic`, invokes `auto_rollback_configuration`, deletes the failed Green ASG, leaves `v2.0.0` serving uninterrupted traffic, and EventBridge emails the SNS alert.
9. **Is Blue-Green rollback instantaneous?**
   - No. Even when old Blue instances are kept alive during the 5-minute `termination_wait_time`, ALB target registration, 2 health checks (`interval = 15s`), and connection draining (`deregistration_delay = 30s`) take ~30–90 seconds. After 5 minutes, rollback requires deploying the previous versioned S3 artifact (~4–6 minutes).
10. **How did you secure Terraform state and sensitive variables?**
    - Remote S3 state in an encrypted, versioned, public-blocked bucket (`terraform/bootstrap`) with native S3 locking (`use_lockfile = true`). Account-specific `backend.hcl` and `local.tfvars` (email) are gitignored; zero AWS credentials exist in Git.
11. **Why separate `requirements.txt` and `requirements-dev.txt`?**
    - Production EC2 instances only install runtime packages (`Flask`, `gunicorn`), keeping servers minimal; test/scan tools (`pytest`, `flake8`, `bandit`) run only inside CodeBuild.
12. **What DevSecOps checks are automated in your pipeline?**
    - IAM least-privilege per service, IMDSv2 enforcement, encrypted EBS & S3, non-root `novacloud` systemd service user, `bandit` SAST scanning in CodeBuild, `flake8` linting, and `pytest` unit tests.
