# Blue-Green Deployment & Rollback Strategy

## 1. How AWS CodeDeploy EC2 Blue-Green Works Here
Unlike ECS Blue-Green (which swaps two separate Target Groups via `target_group_pair_info`), **AWS CodeDeploy for EC2 Auto Scaling Groups** operates using `COPY_AUTO_SCALING_GROUP` + `WITH_TRAFFIC_CONTROL`:

1. **Provision Green:** CodeDeploy clones the current Blue Auto Scaling Group into a new Green Auto Scaling Group (`CodeDeploy_<dg>_...`).
2. **Deploy & Validate Offline:** CodeDeploy runs `ApplicationStop` → `AfterInstall` → `ApplicationStart` → `ValidateService` (`curl http://127.0.0.1:5000/health`) on Green instances **while Blue continues serving 100% of live ALB traffic**.
3. **Health-Gated Traffic Cutover:** Only after `ValidateService` passes does CodeDeploy register Green instances into `novacloud-bg-prod-app-tg`, wait for ALB `/health` checks (`healthy_threshold = 2`, `interval = 15s`), shift traffic to Green, and deregister Blue (`deregistration_delay = 30s`).
4. **Blue Retention Window:** The old Blue ASG stays alive for `termination_wait_time_in_minutes = 5` before terminating, leaving the new Green fleet as the active Blue environment for future releases.

---

## 2. Three Rollback Mechanisms Compared

| Mechanism | When It Triggers | How It Works | Speed & Trade-offs |
| :--- | :--- | :--- | :--- |
| **1. CodeDeploy Automatic Rollback** (`auto_rollback_configuration`) | Configured in `cicd.tf` for `DEPLOYMENT_FAILURE` (e.g., `ValidateService` exits non-zero or EC2 fails ALB health check). | If failure occurs *before* traffic cutover, CodeDeploy stops, deletes the broken Green fleet, and **never touches Blue** (0s user impact). If failure occurs *during* traffic shift, CodeDeploy re-registers Blue and drains Green. | Fastest failure protection; requires old Blue instances to still exist (`termination_wait_time`). |
| **2. Manual Stop / Deployment Reversal** | Operator aborts during the 5-minute `termination_wait_time` window in CodeDeploy Console ("Stop and roll back"). | CodeDeploy re-routes ALB traffic back to the still-warm old Blue ASG and terminates Green. | Works *only* before `termination_wait_time_in_minutes` expires; not instantaneous (~30–60s for ALB registration/drain). |
| **3. New Deployment of Previous Version (`git revert` / S3 Revision)** | Bug is discovered *after* Blue has already been terminated (>5 mins after cutover). | Revert commit on GitHub (`git revert HEAD && git push origin main`) or re-deploy a previous versioned S3 artifact in CodeDeploy. | Takes full build + EC2 boot time (~4–6 mins), but works anytime indefinitely using S3 versioned artifacts. |

---

## 3. Known Limitations & Honest Engineering Constraints
- **Traffic cutover and rollback are NOT instantaneous:** Even with `deregistration_delay = 30s` and `interval = 15s`, ALB target registration, 2 consecutive `/health` passes, and connection draining take roughly **30–90 seconds**.
- **Provisioning time:** Launching a new `t3.micro` Green EC2 instance from Launch Template User Data (`dnf install`, CodeDeploy agent, `pip install`) takes ~2–3 minutes before application hooks run.
- **Terraform State Interaction:** Because `COPY_AUTO_SCALING_GROUP` creates new `CodeDeploy_*` ASGs outside Terraform, `cicd.tf` uses `lifecycle { ignore_changes = [autoscaling_groups] }` and `autoscaling.tf` uses `ignore_changes = [desired_capacity, target_group_arns]` to prevent state drift during normal operations. Before running `terraform destroy`, any active `CodeDeploy_*` ASG must be deleted first (documented in `README.md`).
