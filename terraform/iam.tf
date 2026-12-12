# -----------------------------------------------------------------------------
# EC2 Application Instance Role (Least Privilege: S3 Artifacts Read + SSM + CW)
# -----------------------------------------------------------------------------
data "aws_iam_policy_document" "ec2_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ec2_app" {
  name               = "${local.name_prefix}-ec2-app-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json

  tags = {
    Name = "${local.name_prefix}-ec2-app-role"
  }
}

# SSM Session Manager access (eliminates need for SSH keys or port 22)
resource "aws_iam_role_policy_attachment" "ec2_ssm" {
  role       = aws_iam_role.ec2_app.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# CloudWatch Logs & Metrics publishing
resource "aws_iam_role_policy_attachment" "ec2_cloudwatch" {
  role       = aws_iam_role.ec2_app.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}

# Least-privilege S3 read for CodeDeploy artifacts & AWS CodeDeploy agent bucket
data "aws_iam_policy_document" "ec2_s3_codedeploy" {
  statement {
    sid    = "ReadProjectArtifacts"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:ListBucket"
    ]
    resources = [
      "arn:aws:s3:::${local.name_prefix}-artifacts-*",
      "arn:aws:s3:::${local.name_prefix}-artifacts-*/*"
    ]
  }

  statement {
    sid    = "ReadCodeDeployAgentBucket"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket"
    ]
    resources = [
      "arn:aws:s3:::aws-codedeploy-${var.aws_region}",
      "arn:aws:s3:::aws-codedeploy-${var.aws_region}/*"
    ]
  }
}

resource "aws_iam_role_policy" "ec2_s3_codedeploy" {
  name   = "${local.name_prefix}-ec2-s3-codedeploy"
  role   = aws_iam_role.ec2_app.id
  policy = data.aws_iam_policy_document.ec2_s3_codedeploy.json
}

resource "aws_iam_instance_profile" "ec2_app" {
  name = "${local.name_prefix}-ec2-app-profile"
  role = aws_iam_role.ec2_app.name
}
