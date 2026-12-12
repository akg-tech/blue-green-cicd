"""Unit tests for the NovaCloud Blue-Green Flask application."""

import sys
from pathlib import Path

# Ensure application/ is importable whether pytest runs from repo root or application/
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app import create_app


def test_homepage_returns_200_and_version():
    """Homepage should render with HTTP 200 and display app branding and version."""
    flask_app = create_app()
    client = flask_app.test_client()

    response = client.get("/")
    html = response.get_data(as_text=True)

    assert response.status_code == 200
    assert "NovaCloud Platform" in html
    assert "v1.0.0" in html
    assert "Welcome to NovaCloud" in html


def test_health_endpoint_returns_healthy_json():
    """Health endpoint must return HTTP 200 and status=healthy for ALB/CodeDeploy."""
    flask_app = create_app()
    client = flask_app.test_client()

    response = client.get("/health")
    payload = response.get_json()

    assert response.status_code == 200
    assert payload["status"] == "healthy"
    assert payload["version"] == "1.0.0"
    assert "hostname" in payload
    assert "timestamp" in payload


def test_api_info_endpoint_returns_metadata():
    """Metadata API should return complete deployment environment fields."""
    flask_app = create_app(
        {
            "APP_VERSION": "2.0.0",
            "APP_THEME": "green",
            "RELEASE_TITLE": "Welcome to NovaCloud — New Dashboard Released",
        }
    )
    client = flask_app.test_client()

    response = client.get("/api/info")
    payload = response.get_json()

    assert response.status_code == 200
    assert payload["version"] == "2.0.0"
    assert payload["theme"] == "green"
    assert payload["status"] == "healthy"
    assert "instance_id" in payload
    assert "availability_zone" in payload


def test_unknown_route_returns_404():
    """Unknown paths should cleanly return HTTP 404."""
    flask_app = create_app()
    client = flask_app.test_client()

    response = client.get("/does-not-exist")
    assert response.status_code == 404
