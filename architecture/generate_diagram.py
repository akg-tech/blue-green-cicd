"""Generate clean AWS Blue-Green CI/CD architecture diagram PNG using Pillow."""

import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont


def load_font(size: int, bold: bool = False):
    """Load clean system font on Windows with default fallback."""
    candidates = (
        ["C:/Windows/Fonts/segoeuib.ttf", "C:/Windows/Fonts/arialbd.ttf"]
        if bold
        else ["C:/Windows/Fonts/segoeui.ttf", "C:/Windows/Fonts/arial.ttf"]
    )
    for path in candidates:
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def draw_box(draw, xy, fill, outline, title, lines, title_font, body_font, title_color="#0f172a", width=2):
    """Draw a rounded card with a header title and body lines."""
    x1, y1, x2, y2 = xy
    draw.rounded_rectangle(xy, radius=12, fill=fill, outline=outline, width=width)
    draw.text((x1 + 14, y1 + 10), title, fill=title_color, font=title_font)
    y_cursor = y1 + 36
    for line in lines:
        draw.text((x1 + 14, y_cursor), line, fill="#334155", font=body_font)
        y_cursor += 20


def draw_arrow(draw, start, end, color="#334155", width=3, label=None, font=None):
    """Draw a straight line with an arrowhead and optional midpoint label."""
    x1, y1 = start
    x2, y2 = end
    draw.line([start, end], fill=color, width=width)

    angle = math.atan2(y2 - y1, x2 - x1)
    size = 11
    left = (x2 - size * math.cos(angle - math.pi / 6), y2 - size * math.sin(angle - math.pi / 6))
    right = (x2 - size * math.cos(angle + math.pi / 6), y2 - size * math.sin(angle + math.pi / 6))
    draw.polygon([end, left, right], fill=color)

    if label and font:
        mx, my = (x1 + x2) // 2, (y1 + y2) // 2
        draw.rectangle((mx - 44, my - 11, mx + 44, my + 11), fill="#f8fafc")
        draw.text((mx - 38, my - 9), label, fill=color, font=font)


def main():
    w, h = 1600, 1040
    img = Image.new("RGB", (w, h), "#f8fafc")
    draw = ImageDraw.Draw(img)

    f_h1 = load_font(28, bold=True)
    f_sub = load_font(16, bold=False)
    f_title = load_font(16, bold=True)
    f_body = load_font(13, bold=False)
    f_small = load_font(13, bold=True)

    # Header banner
    draw.rectangle((0, 0, w, 82), fill="#0f172a")
    draw.text((36, 16), "NovaCloud — AWS Blue-Green CI/CD Pipeline Architecture", fill="#ffffff", font=f_h1)
    draw.text(
        (36, 52),
        "Region: ap-southeast-2 (Sydney)  |  IaC: Terraform  |  Zero-Downtime EC2 Auto Scaling Blue-Green Deployment",
        fill="#cbd5e1",
        font=f_sub,
    )

    # Top Row: CI/CD Orchestration Flow
    draw.rounded_rectangle((30, 104, 1570, 286), radius=14, fill="#eff6ff", outline="#93c5fd", width=2)
    draw.text((48, 114), "CI/CD AUTOMATION LAYER (AWS Developer Tools + S3 + SNS)", fill="#1e3a8a", font=f_title)

    draw_box(
        draw, (50, 148, 270, 263), "#ffffff", "#64748b",
        "1. GitHub Repo",
        ["akg-tech/blue-green-cicd", "Branch: main (PR from dev)", "CodeConnections OAuth"],
        f_title, f_body,
    )
    draw_box(
        draw, (320, 148, 560, 263), "#ffffff", "#2563eb",
        "2. AWS CodePipeline",
        ["novacloud-bg-prod-pipeline", "Orchestrates 4 Stages", "IAM Least-Privilege Role"],
        f_title, f_body, title_color="#1d4ed8",
    )
    draw_box(
        draw, (610, 148, 875, 263), "#ffffff", "#2563eb",
        "3. AWS CodeBuild",
        ["Python 3.12 (Linux/Small)", "flake8 + bandit + pytest", "bash -n scripts/*.sh"],
        f_title, f_body, title_color="#1d4ed8",
    )
    draw_box(
        draw, (925, 148, 1185, 263), "#fffbeb", "#d97706",
        "4. Amazon S3 + Approval",
        ["Versioned AES256 Artifacts", "Manual Approval Gate", "SNS Email Notification"],
        f_title, f_body, title_color="#b45309",
    )
    draw_box(
        draw, (1235, 148, 1545, 263), "#ecfdf5", "#059669",
        "5. AWS CodeDeploy",
        ["BLUE_GREEN + Traffic Control", "COPY_AUTO_SCALING_GROUP", "Auto-Rollback on Failure"],
        f_title, f_body, title_color="#047857",
    )

    draw_arrow(draw, (270, 206), (320, 206), "#1d4ed8")
    draw_arrow(draw, (560, 206), (610, 206), "#1d4ed8")
    draw_arrow(draw, (875, 206), (925, 206), "#d97706")
    draw_arrow(draw, (1185, 206), (1235, 206), "#047857")

    # External Users (OUTSIDE VPC)
    draw_box(
        draw, (30, 385, 230, 505), "#f1f5f9", "#475569",
        "End Users / Browser",
        ["Public Internet", "HTTP :80 Requests", "Zero-Downtime Access", "via ALB DNS Endpoint"],
        f_title, f_body,
    )

    # VPC Container (starts cleanly at x=275, outside End Users)
    draw.rounded_rectangle((275, 315, 1185, 1005), radius=16, fill="#ffffff", outline="#0f172a", width=3)
    draw.text((295, 328), "AMAZON VPC (10.0.0.0/16) — Multi-AZ (ap-southeast-2a & ap-southeast-2b)", fill="#0f172a", font=f_title)

    # Public Subnets box
    draw.rounded_rectangle((295, 365, 1165, 535), radius=12, fill="#f0fdf4", outline="#16a34a", width=2)
    draw.text((312, 375), "PUBLIC SUBNETS: 10.0.1.0/24 (AZ-a)  &  10.0.2.0/24 (AZ-b)  —  Route: 0.0.0.0/0 -> Internet Gateway", fill="#166534", font=f_small)

    draw_box(
        draw, (315, 405, 680, 518), "#ffffff", "#16a34a",
        "Application Load Balancer (ALB)",
        ["novacloud-bg-prod-alb (HTTP :80)", "Target Group: port 5000 | Check: /health", "30s Deregistration Delay (Connection Drain)"],
        f_title, f_body, title_color="#15803d",
    )
    draw_box(
        draw, (705, 405, 1005, 518), "#ffffff", "#0284c7",
        "Free-Tier NAT Instance",
        ["t3.micro (AZ-a) + nftables", "source_dest_check = false", "Private Outbound Updates"],
        f_title, f_body, title_color="#0369a1",
    )
    draw_box(
        draw, (1025, 405, 1145, 518), "#ffffff", "#64748b",
        "IGW",
        ["Internet", "Gateway", "Public I/O"],
        f_title, f_body,
    )

    draw_arrow(draw, (230, 455), (315, 455), "#15803d", label="HTTP :80", font=f_small)

    # Private Subnets box (shifted down to y=590 so traffic labels sit cleanly in the gap)
    draw.rounded_rectangle((295, 590, 1165, 985), radius=12, fill="#f8fafc", outline="#1e40af", width=2)
    draw.text((312, 602), "PRIVATE SUBNETS: 10.0.11.0/24 (AZ-a)  &  10.0.12.0/24 (AZ-b)  —  No Public IPs, No SSH Port 22", fill="#1e3a8a", font=f_small)

    # Blue ASG
    draw_box(
        draw, (315, 640, 715, 845), "#dbeafe", "#1d4ed8",
        "BLUE Auto Scaling Group (Current Live v1.0)",
        [
            "EC2 t3.micro (AL2023 + Python 3.12 + Gunicorn)",
            "Encrypted gp3 EBS + IMDSv2 Enforced",
            "Security Group: Ingress ONLY from ALB (:5000)",
            "IAM Profile: S3 Read + SSM + CloudWatch Agent",
            "Drains & terminates 5m after Green cutover",
        ],
        f_title, f_body, title_color="#1e40af", width=3,
    )

    # Green ASG
    draw_box(
        draw, (745, 640, 1145, 845), "#d1fae5", "#047857",
        "GREEN Auto Scaling Group (New Release v2.0)",
        [
            "Provisioned dynamically by CodeDeploy",
            "Lifecycle: Stop -> Install -> Start -> Validate",
            "ValidateService checks localhost:5000/health",
            "Receives ALB traffic ONLY after healthy",
            "Becomes new Blue after successful cutover",
        ],
        f_title, f_body, title_color="#065f46", width=3,
    )

    # S3 Gateway Endpoint
    draw_box(
        draw, (315, 870, 745, 965), "#fef3c7", "#d97706",
        "S3 Gateway VPC Endpoint ($0.00 Always Free)",
        [
            "Private AWS backbone route to S3 artifacts",
            "EC2 pulls CodeDeploy zip without public internet",
        ],
        f_title, f_body, title_color="#92400e",
    )

    # SSM & Security box inside VPC
    draw_box(
        draw, (765, 870, 1145, 965), "#f3e8ff", "#7e22ce",
        "Zero-SSH Management (AWS SSM)",
        [
            "AmazonSSMManagedInstanceCore IAM policy",
            "Session Manager shell access, zero open port 22",
        ],
        f_title, f_body, title_color="#6b21a8",
    )

    # Traffic Arrows ALB -> Blue / Green cleanly inside gap y=535..590
    draw_arrow(draw, (460, 518), (460, 640), "#1d4ed8", label="Live Traffic", font=f_small)
    draw_arrow(draw, (570, 518), (850, 640), "#047857", label="Cutover", font=f_small)

    # Routed CodeDeploy -> Green ASG arrow along clean corridor y=298 then x=1195 -> Green ASG
    draw.line([(1390, 263), (1390, 298), (1195, 298), (1195, 700)], fill="#047857", width=3)
    draw_arrow(draw, (1195, 700), (1145, 700), "#047857", width=3)

    # Right Sidebar: Monitoring, Security & Governance (starts at x=1215)
    draw.rounded_rectangle((1215, 315, 1570, 1005), radius=16, fill="#fef2f2", outline="#dc2626", width=2)
    draw.text((1232, 328), "OBSERVABILITY & SECURITY", fill="#991b1b", font=f_title)

    draw_box(
        draw, (1232, 370, 1552, 560), "#ffffff", "#dc2626",
        "Amazon CloudWatch",
        [
            "Logs (7-day retention):",
            "  /novacloud/prod/app-access",
            "  /novacloud/prod/app-error",
            "  /novacloud/prod/codedeploy-agent",
            "Dashboard: 4 ALB + ASG panels",
        ],
        f_title, f_body, title_color="#b91c1c",
    )

    draw_box(
        draw, (1232, 580, 1552, 775), "#ffffff", "#ea580c",
        "Alarms & EventBridge",
        [
            "ALB UnHealthyHostCount >= 1",
            "ALB Target 5XX Count >= 3",
            "EC2 ASG CPU > 80%",
            "EventBridge: CodeDeploy /",
            "CodePipeline Failures -> SNS",
        ],
        f_title, f_body, title_color="#c2410c",
    )

    draw_box(
        draw, (1232, 795, 1552, 985), "#ffffff", "#334155",
        "DevSecOps & Cost Guardrails",
        [
            "No root usage (IAM user + MFA)",
            "Encrypted S3 + EBS (AES256)",
            "Remote TF State in S3 + Locking",
            "Free-Tier t3.micro + $0 S3 VPCE",
            "Tagged for full terraform destroy",
        ],
        f_title, f_body, title_color="#0f172a",
    )

    out_path = Path(__file__).resolve().parents[1] / "architecture" / "architecture-diagram.png"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    img.save(out_path, format="PNG")
    print(f"Saved diagram to {out_path}")


if __name__ == "__main__":
    main()
