#!/bin/bash
set -euo pipefail

echo "[ApplicationStart] Starting novacloud.service..."
systemctl start novacloud
sleep 2

if ! systemctl is-active --quiet novacloud; then
  echo "[ApplicationStart] ERROR: novacloud.service failed to stay active."
  systemctl status novacloud --no-pager || true
  journalctl -u novacloud -n 30 --no-pager || true
  exit 1
fi

echo "[ApplicationStart] novacloud.service is active and running."
