project_name  = "novacloud-bg"
environment   = "prod"
aws_region    = "ap-southeast-2"
nat_mode      = "instance"
instance_type = "t3.micro"

# Temporary fallback while AWS Support Case 179708010300204 (CodeBuild quota L-9D07B6EF = 0) is pending.
# CI checks (flake8, bandit, pytest, script syntax) run via GitHub Actions; set true once quota >= 1.
enable_codebuild         = false
termination_wait_minutes = 2
