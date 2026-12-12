# -----------------------------------------------------------------------------
# 1. CloudWatch Log Groups (7-day retention to minimize storage cost)
# -----------------------------------------------------------------------------
resource "aws_cloudwatch_log_group" "app_access" {
  name              = "/novacloud/prod/app-access"
  retention_in_days = 7

  tags = {
    Name = "${local.name_prefix}-app-access-logs"
  }
}

resource "aws_cloudwatch_log_group" "app_error" {
  name              = "/novacloud/prod/app-error"
  retention_in_days = 7

  tags = {
    Name = "${local.name_prefix}-app-error-logs"
  }
}

resource "aws_cloudwatch_log_group" "codedeploy_agent" {
  name              = "/novacloud/prod/codedeploy-agent"
  retention_in_days = 7

  tags = {
    Name = "${local.name_prefix}-codedeploy-logs"
  }
}

# -----------------------------------------------------------------------------
# 2. SNS Topic for CloudWatch Alarms & Deployment Failure Alerts
# -----------------------------------------------------------------------------
resource "aws_sns_topic" "alerts" {
  name = "${local.name_prefix}-alerts"

  tags = {
    Name = "${local.name_prefix}-alerts"
  }
}

resource "aws_sns_topic_subscription" "alert_email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

data "aws_iam_policy_document" "alerts_topic_policy" {
  statement {
    sid     = "AllowCloudWatchAndEventBridgePublish"
    effect  = "Allow"
    actions = ["sns:Publish"]
    resources = [
      aws_sns_topic.alerts.arn
    ]

    principals {
      type = "Service"
      identifiers = [
        "cloudwatch.amazonaws.com",
        "events.amazonaws.com"
      ]
    }
  }
}

resource "aws_sns_topic_policy" "alerts" {
  arn    = aws_sns_topic.alerts.arn
  policy = data.aws_iam_policy_document.alerts_topic_policy.json
}

# -----------------------------------------------------------------------------
# 3. CloudWatch Metric Alarms (3 alarms — Free Tier includes 10 alarms/month)
# -----------------------------------------------------------------------------
resource "aws_cloudwatch_metric_alarm" "alb_unhealthy_hosts" {
  alarm_name          = "${local.name_prefix}-alb-unhealthy-hosts"
  alarm_description   = "Triggers when one or more targets behind the ALB fail /health checks"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "UnHealthyHostCount"
  namespace           = "AWS/ApplicationELB"
  period              = 60
  statistic           = "Maximum"
  threshold           = 1
  treat_missing_data  = "notBreaching"

  dimensions = {
    TargetGroup  = aws_lb_target_group.app.arn_suffix
    LoadBalancer = aws_lb.main.arn_suffix
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]
}

resource "aws_cloudwatch_metric_alarm" "alb_5xx_errors" {
  alarm_name          = "${local.name_prefix}-alb-target-5xx"
  alarm_description   = "Triggers when backend targets return 3 or more HTTP 5xx errors in 1 minute"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "HTTPCode_Target_5XX_Count"
  namespace           = "AWS/ApplicationELB"
  period              = 60
  statistic           = "Sum"
  threshold           = 3
  treat_missing_data  = "notBreaching"

  dimensions = {
    TargetGroup  = aws_lb_target_group.app.arn_suffix
    LoadBalancer = aws_lb.main.arn_suffix
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]
}

resource "aws_cloudwatch_metric_alarm" "asg_high_cpu" {
  alarm_name          = "${local.name_prefix}-asg-high-cpu"
  alarm_description   = "Triggers when average EC2 CPU exceeds 80% for 10 minutes"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  treat_missing_data  = "notBreaching"

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.blue.name
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
}

# -----------------------------------------------------------------------------
# 4. EventBridge Rule for CodeDeploy & CodePipeline Failure Notifications
# -----------------------------------------------------------------------------
resource "aws_cloudwatch_event_rule" "deployment_failures" {
  name        = "${local.name_prefix}-deployment-failures"
  description = "Notify via SNS whenever a CodeDeploy deployment or CodePipeline execution fails"

  event_pattern = jsonencode({
    source = ["aws.codedeploy", "aws.codepipeline"]
    detail = {
      state = ["FAILURE", "STOPPED", "FAILED"]
    }
  })

  tags = {
    Name = "${local.name_prefix}-deployment-failures"
  }
}

resource "aws_cloudwatch_event_target" "deployment_failures_sns" {
  rule      = aws_cloudwatch_event_rule.deployment_failures.name
  target_id = "SendToAlertsSNS"
  arn       = aws_sns_topic.alerts.arn
}

# -----------------------------------------------------------------------------
# 5. CloudWatch Dashboard (Free Tier includes up to 3 dashboards)
# -----------------------------------------------------------------------------
resource "aws_cloudwatch_dashboard" "main" {
  dashboard_name = "${local.name_prefix}-observability"

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6
        properties = {
          title   = "ALB Target Health (Healthy vs Unhealthy)"
          region  = var.aws_region
          stat    = "Average"
          period  = 60
          view    = "timeSeries"
          stacked = false
          metrics = [
            ["AWS/ApplicationELB", "HealthyHostCount", "TargetGroup", aws_lb_target_group.app.arn_suffix, "LoadBalancer", aws_lb.main.arn_suffix],
            [".", "UnHealthyHostCount", ".", ".", ".", "."]
          ]
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 0
        width  = 12
        height = 6
        properties = {
          title  = "ALB Request Count & Target Response Time"
          region = var.aws_region
          period = 60
          view   = "timeSeries"
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", aws_lb.main.arn_suffix, { stat = "Sum" }],
            [".", "TargetResponseTime", ".", ".", { stat = "Average", yAxis = "right" }]
          ]
        }
      },
      {
        type   = "metric"
        x      = 0
        y      = 6
        width  = 12
        height = 6
        properties = {
          title  = "ALB HTTP Status Codes (2XX / 4XX / 5XX)"
          region = var.aws_region
          stat   = "Sum"
          period = 60
          view   = "timeSeries"
          metrics = [
            ["AWS/ApplicationELB", "HTTPCode_Target_2XX_Count", "TargetGroup", aws_lb_target_group.app.arn_suffix, "LoadBalancer", aws_lb.main.arn_suffix],
            [".", "HTTPCode_Target_4XX_Count", ".", ".", ".", "."],
            [".", "HTTPCode_Target_5XX_Count", ".", ".", ".", "."]
          ]
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 6
        width  = 12
        height = 6
        properties = {
          title  = "EC2 Auto Scaling Group CPU Utilization (%)"
          region = var.aws_region
          stat   = "Average"
          period = 60
          view   = "timeSeries"
          metrics = [
            ["AWS/EC2", "CPUUtilization", "AutoScalingGroupName", aws_autoscaling_group.blue.name]
          ]
        }
      }
    ]
  })
}
