# AWS Cost Estimate & Resource Hygiene

> **Transparency Notice:** This architecture is **NOT 100% guaranteed free** for all accounts. While every component is right-sized for the AWS Free Tier / AWS Free Plan credits (`$100 USD`), resources left running 24/7 outside Free Tier allowances will incur hourly charges. Always run `terraform destroy` after demonstrations.

---

## 1. Service-by-Service Cost Breakdown (`ap-southeast-2` Ballpark)

| AWS Service / Resource | Configuration | Free Tier / Always Free? | Approx. Hourly / Unit Rate | Est. 5-Hr Demo Session | Est. If Left 24/7 (1 Month) |
| :--- | :--- | :--- | :--- | :---: | :---: |
| **EC2 App + NAT (`t3.micro` × 2)** | 1 NAT + 1 Blue App (briefly 3 during cutover) | **12-mo Free Tier** (750 hrs/mo total) | ~\$0.013/hr each in `ap-southeast-2` | **\$0.00** (Free Tier) or ~\$0.13 | ~\$19.00 (outside Free Tier) |
| **EBS Storage (`gp3` 10 GB × 2)** | Encrypted root volumes | **12-mo Free Tier** (30 GB/mo) | ~\$0.096/GB-mo | **\$0.00** | ~\$1.92 (outside Free Tier) |
| **Application Load Balancer** | 1 Internet-facing ALB | **12-mo Free Tier** (750 hrs + 15 LCUs) | ~\$0.0252/hr + LCU | **\$0.00** (Free Tier) or ~\$0.13 | ~\$18.50+ |
| **NAT Instance vs NAT Gateway** | `nat_mode = "instance"` (`t3.micro`) | Uses EC2 750h Free Tier (vs NAT GW **\$0.059/hr = \$43/mo** NOT Free Tier) | Saved ~\$43/mo vs NAT GW | **\$0.00** | Saved ~\$43/mo |
| **S3 Gateway VPC Endpoint** | Private S3 access for VPC | **Always Free** | \$0.00 | **\$0.00** | **\$0.00** |
| **AWS CodePipeline (V1)** | 1 Pipeline | **Always Free** (1 active pipeline/mo) | \$1.00/mo per extra pipeline | **\$0.00** | **\$0.00** |
| **AWS CodeBuild** | `BUILD_GENERAL1_SMALL` | **Always Free** (100 build mins/mo) | ~\$0.005/min after 100 mins | **\$0.00** | **\$0.00** (under 100 mins) |
| **AWS CodeDeploy (EC2)** | Server Blue-Green | **Always Free** for AWS EC2 | \$0.00 | **\$0.00** | **\$0.00** |
| **Amazon S3 (Artifacts + State)** | AES256, Versioned | 5 GB / 20k GET / 2k PUT (12-mo) | ~\$0.025/GB-mo | ~\$0.00 | <\$0.10 |
| **CloudWatch Logs, 3 Alarms, 1 Dashboard** | 7-day log retention | **Always Free** (10 alarms, 3 dashboards, 5 GB logs) | \$0.00 within limits | **\$0.00** | **\$0.00** |
| **Amazon SNS (Email)** | Approvals & Alerts | **Always Free** (1,000 emails/mo) | \$0.00 | **\$0.00** | **\$0.00** |

**Estimated Total Cost for Active Lab + Demo (destroyed afterward):** **\$0.00 – \$1.00** (covered by Free Tier & Free Plan credits).

---

## 2. Resource Tagging Policy
Applied automatically via Terraform `default_tags` in `terraform/providers.tf`:
- `Project = "novacloud-bg"`
- `Environment = "prod"` (or `"dev"`)
- `ManagedBy = "Terraform"`
- `Owner = "btech-devops-student"`

---

## 3. Complete Cleanup Procedure (Stop All Billing)
Run these commands from `terraform/` once demonstration and recording are complete:

```powershell
# 1. Delete any CodeDeploy-created Green/Blue ASGs outside Terraform state first
$asgs = aws autoscaling describe-auto-scaling-groups --query "AutoScalingGroups[?starts_with(AutoScalingGroupName, 'CodeDeploy_')].AutoScalingGroupName" --output text
foreach ($asg in ($asgs -split "\s+" | Where-Object { $_ })) {
  aws autoscaling delete-auto-scaling-group --auto-scaling-group-name $asg --force-delete
}

# 2. Destroy all Terraform-managed infrastructure (ALB, EC2, VPC, Pipeline, S3 Artifacts, CloudWatch)
terraform destroy -var-file="environments\prod.tfvars" -var-file="local.tfvars"
```

*(Optional: To also delete the remote S3 state bucket in `terraform/bootstrap`, set `force_destroy = true` and run `terraform destroy` inside `terraform/bootstrap` after emptying versions.)*
