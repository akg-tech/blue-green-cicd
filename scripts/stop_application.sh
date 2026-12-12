#!/bin/bash
set -euo pipefail

echo "[ApplicationStop] Stopping novacloud.service if running..."
if systemctl list-unit-files | grep -q '^novacloud\.service'; then
  if systemctl is-active --quiet novacloud; then
    systemctl stop novacloud
    echo "[ApplicationStop] novacloud.service stopped."
  else
    echo "[ApplicationStop] novacloud.service already inactive."
  fi
else
  echo "[ApplicationStop] novacloud.service not yet installed; skipping."
fi
