"""NovaCloud Web Application - Blue-Green CI/CD Demo App."""

from __future__ import annotations

from datetime import datetime, timezone
from functools import lru_cache
import http.client
import os
import platform
import socket
from flask import Flask, jsonify, render_template


DEFAULT_CONFIG = {
    "APP_NAME": "NovaCloud Platform",
    "APP_VERSION": "3.0.0-broken",
    "RELEASE_TITLE": "Welcome to NovaCloud — v3.0.0 Broken Release Test",
    "RELEASE_NOTES": (
        "Controlled faulty release designed to fail EC2 ValidateService health checks "
        "before ALB cutover and trigger CodeDeploy automatic rollback."
    ),
    "APP_THEME": "green",
    "DEPLOY_ENV": "production",
}


def _imds_request(method: str, path: str, headers: dict[str, str]) -> str | None:
    """Send a single link-local IMDSv2 HTTP request with a strict timeout."""
    conn = http.client.HTTPConnection("169.254.169.254", port=80, timeout=0.25)
    try:
        conn.request(method, path, headers=headers)
        resp = conn.getresponse()
        if resp.status == 200:
            return resp.read().decode("utf-8")
        return None
    finally:
        conn.close()


@lru_cache(maxsize=1)
def get_ec2_metadata() -> dict[str, str]:
    """Fetch EC2 instance ID and AZ via IMDSv2; fall back gracefully when local."""
    metadata = {
        "instance_id": "local-workstation",
        "availability_zone": "local-dev",
    }
    try:
        token = _imds_request(
            "PUT",
            "/latest/api/token",
            {"X-aws-ec2-metadata-token-ttl-seconds": "60"},
        )
        if not token:
            return metadata

        headers = {"X-aws-ec2-metadata-token": token}
        for key, path in (
            ("instance_id", "/latest/meta-data/instance-id"),
            ("availability_zone", "/latest/meta-data/placement/availability-zone"),
        ):
            value = _imds_request("GET", path, headers)
            if value:
                metadata[key] = value
    except (http.client.HTTPException, TimeoutError, OSError):
        # Expected outside EC2 (e.g., local Windows dev or CodeBuild unit tests)
        pass
    return metadata


def create_app(test_config: dict | None = None) -> Flask:
    """Application factory for creating configured Flask instances."""
    app = Flask(__name__)

    for key, default_val in DEFAULT_CONFIG.items():
        app.config[key] = os.environ.get(key, default_val)

    if test_config:
        app.config.update(test_config)

    @app.route("/")
    def index():
        """Render the production homepage showing version and instance details."""
        ec2_meta = get_ec2_metadata()
        context = {
            "app_name": app.config["APP_NAME"],
            "app_version": app.config["APP_VERSION"],
            "release_title": app.config["RELEASE_TITLE"],
            "release_notes": app.config["RELEASE_NOTES"],
            "app_theme": app.config["APP_THEME"],
            "deploy_env": app.config["DEPLOY_ENV"],
            "hostname": socket.gethostname(),
            "instance_id": ec2_meta["instance_id"],
            "availability_zone": ec2_meta["availability_zone"],
            "python_version": platform.python_version(),
            "timestamp": datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S UTC"),
            "health_status": "HEALTHY",
        }
        return render_template("index.html", **context)

    @app.route("/health")
    def health():
        """Lightweight health check endpoint for ALB and CodeDeploy ValidateService."""
        ec2_meta = get_ec2_metadata()
        # Controlled failure only on real EC2 instances to demonstrate CodeDeploy auto-rollback
        if (
            app.config["APP_VERSION"].endswith("-broken")
            and ec2_meta["instance_id"].startswith("i-")
        ):
            return (
                jsonify(
                    {
                        "status": "unhealthy",
                        "reason": "Simulated production dependency failure in v3.0.0-broken",
                        "app": app.config["APP_NAME"],
                        "version": app.config["APP_VERSION"],
                        "instance_id": ec2_meta["instance_id"],
                    }
                ),
                503,
            )
        return (
            jsonify(
                {
                    "status": "healthy",
                    "app": app.config["APP_NAME"],
                    "version": app.config["APP_VERSION"],
                    "hostname": socket.gethostname(),
                    "timestamp": datetime.now(timezone.utc).isoformat(),
                }
            ),
            200,
        )

    @app.route("/api/info")
    def api_info():
        """JSON metadata endpoint for automated verification scripts."""
        ec2_meta = get_ec2_metadata()
        return (
            jsonify(
                {
                    "app_name": app.config["APP_NAME"],
                    "version": app.config["APP_VERSION"],
                    "release_title": app.config["RELEASE_TITLE"],
                    "theme": app.config["APP_THEME"],
                    "environment": app.config["DEPLOY_ENV"],
                    "hostname": socket.gethostname(),
                    "instance_id": ec2_meta["instance_id"],
                    "availability_zone": ec2_meta["availability_zone"],
                    "status": "healthy",
                }
            ),
            200,
        )

    return app


app = create_app()

if __name__ == "__main__":
    port = int(os.environ.get("PORT", "5000"))
    # Bind to 0.0.0.0 only inside container/EC2 when explicitly needed; 127.0.0.1 locally
    host = os.environ.get("HOST", "127.0.0.1")
    app.run(host=host, port=port, debug=False)
