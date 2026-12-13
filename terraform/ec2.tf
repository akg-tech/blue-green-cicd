# -----------------------------------------------------------------------------
# Launch Template for Application EC2 Instances (Private Subnets, AL2023)
# -----------------------------------------------------------------------------
resource "aws_launch_template" "app" {
  name_prefix   = "${local.name_prefix}-app-lt-"
  image_id      = data.aws_ami.al2023.id
  instance_type = var.instance_type

  iam_instance_profile {
    arn = aws_iam_instance_profile.ec2_app.arn
  }

  vpc_security_group_ids = [aws_security_group.app_ec2.id]

  # Enforce IMDSv2 (Security best practice)
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  # Encrypt root EBS volume at rest
  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size           = 10
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  user_data = base64encode(<<EOF
#!/bin/bash
set -euxo pipefail

# 1. Install runtime tools, Python 3.12, Ruby (for CodeDeploy agent), and CloudWatch agent
dnf install -y ruby wget python3.12 amazon-cloudwatch-agent
python3.12 -m ensurepip --upgrade || dnf install -y python3.12-pip

# 2. Create dedicated non-root application user and directories
id -u novacloud &>/dev/null || useradd --system --home /opt/novacloud-app --shell /sbin/nologin novacloud
mkdir -p /opt/novacloud-app /var/log/novacloud

# 3. Install initial baseline Flask + Gunicorn so ALB health checks pass immediately
python3.12 -m venv /opt/novacloud-app/venv
/opt/novacloud-app/venv/bin/pip install --no-cache-dir Flask==3.1.0 gunicorn==23.0.0

cat <<'APP' > /opt/novacloud-app/app.py
import socket
from flask import Flask, jsonify

app = Flask(__name__)

@app.route("/")
def index():
    return (
        "<h1>NovaCloud Platform — Infrastructure Bootstrap Ready</h1>"
        f"<p>Version: 0.9.0-bootstrap | Host: {socket.gethostname()}</p>"
        "<p>Waiting for CodeDeploy v1.0.0 release via CodePipeline.</p>"
    )

@app.route("/health")
def health():
    return jsonify({"status": "healthy", "version": "0.9.0-bootstrap"}), 200
APP

chown -R novacloud:novacloud /opt/novacloud-app /var/log/novacloud

cat <<'UNIT' > /etc/systemd/system/novacloud.service
[Unit]
Description=NovaCloud Flask Gunicorn Service
After=network.target

[Service]
User=novacloud
Group=novacloud
WorkingDirectory=/opt/novacloud-app
Environment="PATH=/opt/novacloud-app/venv/bin"
ExecStart=/opt/novacloud-app/venv/bin/gunicorn --workers 2 --bind 0.0.0.0:${var.app_port} --access-logfile /var/log/novacloud/access.log --error-logfile /var/log/novacloud/error.log app:app
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
UNIT

systemctl daemon-reload
systemctl enable novacloud
systemctl start novacloud

# 4. Install and start AWS CodeDeploy Agent LAST so user_data never races with CodeDeploy hooks
cd /tmp
wget -q "https://aws-codedeploy-${var.aws_region}.s3.${var.aws_region}.amazonaws.com/latest/install" -O install
chmod +x ./install
./install auto
systemctl enable codedeploy-agent
systemctl start codedeploy-agent
EOF
  )

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name = "${local.name_prefix}-app-instance"
    }
  }

  tags = {
    Name = "${local.name_prefix}-app-lt"
  }
}
