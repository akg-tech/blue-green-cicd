#!/bin/bash
set -euo pipefail

APP_DIR="/opt/novacloud-app"
LOG_DIR="/var/log/novacloud"
SERVICE_USER="novacloud"

echo "[AfterInstall] Ensuring service user and directories exist..."
id -u "${SERVICE_USER}" &>/dev/null || useradd --system --home "${APP_DIR}" --shell /sbin/nologin "${SERVICE_USER}"
mkdir -p "${APP_DIR}" "${LOG_DIR}"
touch "${LOG_DIR}/access.log" "${LOG_DIR}/error.log"

echo "[AfterInstall] Setting up Python 3.12 virtual environment and installing dependencies..."
PYTHON_BIN=$(command -v python3.12 || command -v python3)
if [ ! -d "${APP_DIR}/venv" ]; then
  "${PYTHON_BIN}" -m venv "${APP_DIR}/venv"
fi

"${APP_DIR}/venv/bin/pip" install --no-cache-dir -r "${APP_DIR}/requirements.txt"

chown -R "${SERVICE_USER}:${SERVICE_USER}" "${APP_DIR}" "${LOG_DIR}"

echo "[AfterInstall] Writing systemd unit file for novacloud.service..."
cat <<'EOF' > /etc/systemd/system/novacloud.service
[Unit]
Description=NovaCloud Flask Gunicorn Service
After=network.target

[Service]
User=novacloud
Group=novacloud
WorkingDirectory=/opt/novacloud-app
Environment="PATH=/opt/novacloud-app/venv/bin"
Environment="DEPLOY_ENV=production"
ExecStart=/opt/novacloud-app/venv/bin/gunicorn --workers 2 --bind 0.0.0.0:5000 --access-logfile /var/log/novacloud/access.log --error-logfile /var/log/novacloud/error.log app:app
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable novacloud

echo "[AfterInstall] Configuring CloudWatch Agent for application and CodeDeploy logs..."
if command -v amazon-cloudwatch-agent-ctl &>/dev/null; then
  cat <<'CWEOF' > /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json
{
  "logs": {
    "logs_collected": {
      "files": {
        "collect_list": [
          {
            "file_path": "/var/log/novacloud/access.log",
            "log_group_name": "/novacloud/prod/app-access",
            "log_stream_name": "{instance_id}"
          },
          {
            "file_path": "/var/log/novacloud/error.log",
            "log_group_name": "/novacloud/prod/app-error",
            "log_stream_name": "{instance_id}"
          },
          {
            "file_path": "/var/log/aws/codedeploy-agent/codedeploy-agent.log",
            "log_group_name": "/novacloud/prod/codedeploy-agent",
            "log_stream_name": "{instance_id}"
          }
        ]
      }
    }
  }
}
CWEOF
  /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
    -a fetch-config -m ec2 -s -c file:/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json || true
fi

echo "[AfterInstall] Dependencies and configuration complete."
