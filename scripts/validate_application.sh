#!/bin/bash
set -euo pipefail

HEALTH_URL="http://127.0.0.1:5000/health"
MAX_RETRIES=15
SLEEP_SECONDS=2

echo "[ValidateService] Verifying application health at ${HEALTH_URL}..."

for attempt in $(seq 1 "${MAX_RETRIES}"); do
  HTTP_CODE=$(curl -s -o /tmp/health_response.json -w "%{http_code}" "${HEALTH_URL}" || echo "000")
  if [ "${HTTP_CODE}" = "200" ] && grep -Eq '"status"[[:space:]]*:[[:space:]]*"healthy"' /tmp/health_response.json && ! grep -q '0\.9\.0-bootstrap' /tmp/health_response.json; then
    echo "[ValidateService] Health check PASSED on attempt ${attempt}:"
    cat /tmp/health_response.json
    echo ""
    exit 0
  fi
  echo "[ValidateService] Attempt ${attempt}/${MAX_RETRIES} returned HTTP ${HTTP_CODE}. Retrying in ${SLEEP_SECONDS}s..."
  sleep "${SLEEP_SECONDS}"
done

echo "[ValidateService] ERROR: Application failed health validation after ${MAX_RETRIES} attempts."
cat /tmp/health_response.json 2>/dev/null || true
exit 1
