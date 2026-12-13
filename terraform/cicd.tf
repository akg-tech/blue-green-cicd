# -----------------------------------------------------------------------------
# 1. Versioned, Encrypted S3 Bucket for CodePipeline & CodeBuild Artifacts
# -----------------------------------------------------------------------------
resource "random_id" "artifacts_suffix" {
  byte_length = 4
}

resource "aws_s3_bucket" "artifacts" {
  bucket        = "${local.name_prefix}-artifacts-${data.aws_caller_identity.current.account_id}-${random_id.artifacts_suffix.hex}"
  force_destroy = true

  tags = {
    Name = "${local.name_prefix}-artifacts"
  }
}

resource "aws_s3_bucket_versioning" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "artifacts" {
  bucket                  = aws_s3_bucket.artifacts.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# -----------------------------------------------------------------------------
# 2. GitHub Connection via AWS CodeConnections (One-time manual OAuth required)
# -----------------------------------------------------------------------------
resource "aws_codestarconnections_connection" "github" {
  name          = "${local.name_prefix}-github"
  provider_type = "GitHub"

  tags = {
    Name = "${local.name_prefix}-github"
  }
}

# -----------------------------------------------------------------------------
# 3. SNS Topic & Email Subscription for Manual Production Approval
# -----------------------------------------------------------------------------
resource "aws_sns_topic" "approvals" {
  name = "${local.name_prefix}-approvals"

  tags = {
    Name = "${local.name_prefix}-approvals"
  }
}

resource "aws_sns_topic_subscription" "approval_email" {
  topic_arn = aws_sns_topic.approvals.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# -----------------------------------------------------------------------------
# 4. AWS CodeBuild Project (Lint, Bandit SAST Scan, Pytest, Artifact Bundle)
# -----------------------------------------------------------------------------
resource "aws_codebuild_project" "app" {
  name          = "${local.name_prefix}-build"
  description   = "Build, unit test, security scan, and package NovaCloud web app"
  service_role  = aws_iam_role.codebuild.arn
  build_timeout = 15

  artifacts {
    type = "CODEPIPELINE"
  }

  environment {
    compute_type                = "BUILD_GENERAL1_SMALL"
    image                       = "aws/codebuild/amazonlinux2-x86_64-standard:5.0"
    type                        = "LINUX_CONTAINER"
    image_pull_credentials_type = "CODEBUILD"
  }

  source {
    type      = "CODEPIPELINE"
    buildspec = "buildspec.yml"
  }

  logs_config {
    cloudwatch_logs {
      group_name = "/aws/codebuild/${local.name_prefix}-build"
      status     = "ENABLED"
    }
  }

  tags = {
    Name = "${local.name_prefix}-build"
  }
}

# -----------------------------------------------------------------------------
# 5. AWS CodeDeploy Application & Genuine Blue-Green Deployment Group
# -----------------------------------------------------------------------------
resource "aws_codedeploy_app" "app" {
  name             = "${local.name_prefix}-codedeploy-app"
  compute_platform = "Server"

  tags = {
    Name = "${local.name_prefix}-codedeploy-app"
  }
}

resource "aws_codedeploy_deployment_group" "app" {
  app_name               = aws_codedeploy_app.app.name
  deployment_group_name  = "${local.name_prefix}-dg"
  service_role_arn       = aws_iam_role.codedeploy.arn
  deployment_config_name = "CodeDeployDefault.AllAtOnce"
  autoscaling_groups     = [aws_autoscaling_group.blue.name]

  deployment_style {
    deployment_option = "WITH_TRAFFIC_CONTROL"
    deployment_type   = "BLUE_GREEN"
  }

  blue_green_deployment_config {
    deployment_ready_option {
      action_on_timeout = "CONTINUE_DEPLOYMENT"
    }

    green_fleet_provisioning_option {
      action = "COPY_AUTO_SCALING_GROUP"
    }

    terminate_blue_instances_on_deployment_success {
      action                           = "TERMINATE"
      termination_wait_time_in_minutes = var.termination_wait_minutes
    }
  }

  load_balancer_info {
    target_group_info {
      name = aws_lb_target_group.app.name
    }
  }

  auto_rollback_configuration {
    enabled = true
    events  = ["DEPLOYMENT_FAILURE"]
  }

  # CodeDeploy updates active ASG on Blue-Green cutover; avoid Terraform state drift
  lifecycle {
    ignore_changes = [autoscaling_groups]
  }

  tags = {
    Name = "${local.name_prefix}-dg"
  }
}

# -----------------------------------------------------------------------------
# 6. AWS CodePipeline (Source -> Build/Test -> Manual Approval -> Blue-Green Deploy)
# -----------------------------------------------------------------------------
resource "aws_codepipeline" "app" {
  name     = "${local.name_prefix}-pipeline"
  role_arn = aws_iam_role.codepipeline.arn

  artifact_store {
    location = aws_s3_bucket.artifacts.bucket
    type     = "S3"
  }

  stage {
    name = "Source"

    action {
      name             = "GitHub_Source"
      category         = "Source"
      owner            = "AWS"
      provider         = "CodeStarSourceConnection"
      version          = "1"
      output_artifacts = ["source_output"]

      configuration = {
        ConnectionArn        = aws_codestarconnections_connection.github.arn
        FullRepositoryId     = var.github_repo
        BranchName           = var.github_branch
        OutputArtifactFormat = "CODE_ZIP"
      }
    }
  }

  dynamic "stage" {
    for_each = var.enable_codebuild ? [1] : []
    content {
      name = "Build_and_Test"

      action {
        name             = "CodeBuild_Test_Package"
        category         = "Build"
        owner            = "AWS"
        provider         = "CodeBuild"
        version          = "1"
        input_artifacts  = ["source_output"]
        output_artifacts = ["build_output"]

        configuration = {
          ProjectName = aws_codebuild_project.app.name
        }
      }
    }
  }

  stage {
    name = "Manual_Approval"

    action {
      name     = "Production_Release_Approval"
      category = "Approval"
      owner    = "AWS"
      provider = "Manual"
      version  = "1"

      configuration = {
        NotificationArn = aws_sns_topic.approvals.arn
        CustomData      = "Verify CI unit tests and Bandit security scan passed before releasing to Green production fleet."
      }
    }
  }

  stage {
    name = "Blue_Green_Deploy"

    action {
      name            = "CodeDeploy_Blue_Green"
      category        = "Deploy"
      owner           = "AWS"
      provider        = "CodeDeploy"
      version         = "1"
      input_artifacts = var.enable_codebuild ? ["build_output"] : ["source_output"]

      configuration = {
        ApplicationName     = aws_codedeploy_app.app.name
        DeploymentGroupName = aws_codedeploy_deployment_group.app.deployment_group_name
      }
    }
  }

  tags = {
    Name = "${local.name_prefix}-pipeline"
  }
}
