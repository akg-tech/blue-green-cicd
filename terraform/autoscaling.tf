# -----------------------------------------------------------------------------
# Initial Blue Auto Scaling Group (Private Subnets across 2 AZs)
# CodeDeploy Blue-Green copies this ASG to create parallel Green ASGs.
# -----------------------------------------------------------------------------
resource "aws_autoscaling_group" "blue" {
  name                      = "${local.name_prefix}-blue-asg"
  min_size                  = var.asg_min_size
  max_size                  = var.asg_max_size
  desired_capacity          = var.asg_desired_capacity
  vpc_zone_identifier       = aws_subnet.private[*].id
  target_group_arns         = [aws_lb_target_group.app.arn]
  health_check_type         = "ELB"
  health_check_grace_period = 240
  force_delete              = true

  launch_template {
    id      = aws_launch_template.app.id
    version = "$Latest"
  }

  # Allow CodeDeploy to adjust targets/capacity during Blue-Green deployments without drift
  lifecycle {
    ignore_changes = [
      desired_capacity,
      target_group_arns
    ]
  }

  tag {
    key                 = "Name"
    value               = "${local.name_prefix}-blue-asg"
    propagate_at_launch = true
  }

  tag {
    key                 = "EnvironmentRole"
    value               = "Blue"
    propagate_at_launch = true
  }
}

# -----------------------------------------------------------------------------
# Target Tracking Scaling Policy (Scales out if average CPU > 70%)
# -----------------------------------------------------------------------------
resource "aws_autoscaling_policy" "cpu_target" {
  name                   = "${local.name_prefix}-cpu-target-policy"
  autoscaling_group_name = aws_autoscaling_group.blue.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 70.0
  }
}
