# -----------------------------------------------------------------------------
# 1. Application Load Balancer Security Group (Public Facing - HTTP :80)
# -----------------------------------------------------------------------------
resource "aws_security_group" "alb" {
  name        = "${local.name_prefix}-alb-sg"
  description = "Allow public HTTP traffic to ALB and forward only to app EC2 instances"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${local.name_prefix}-alb-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "alb_http_in" {
  security_group_id = aws_security_group.alb.id
  description       = "Allow HTTP from internet to ALB"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "alb_to_ec2" {
  security_group_id            = aws_security_group.alb.id
  description                  = "Forward traffic from ALB to EC2 app port"
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
  referenced_security_group_id = aws_security_group.app_ec2.id
}

# -----------------------------------------------------------------------------
# 2. Private Application EC2 Security Group (NO public SSH port 22)
# -----------------------------------------------------------------------------
resource "aws_security_group" "app_ec2" {
  name        = "${local.name_prefix}-app-ec2-sg"
  description = "Allow app traffic ONLY from ALB; allow outbound HTTPS/HTTP for AWS APIs & updates"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${local.name_prefix}-app-ec2-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "ec2_from_alb" {
  security_group_id            = aws_security_group.app_ec2.id
  description                  = "Allow application traffic only from ALB Security Group"
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
  referenced_security_group_id = aws_security_group.alb.id
}

resource "aws_vpc_security_group_egress_rule" "ec2_https_out" {
  security_group_id = aws_security_group.app_ec2.id
  description       = "Allow outbound HTTPS for CodeDeploy, S3, SSM, CloudWatch, and packages"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "ec2_http_out" {
  security_group_id = aws_security_group.app_ec2.id
  description       = "Allow outbound HTTP for OS package mirrors if required"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

# -----------------------------------------------------------------------------
# 3. NAT Instance Security Group (Only created when nat_mode = "instance")
# -----------------------------------------------------------------------------
resource "aws_security_group" "nat_instance" {
  count = var.nat_mode == "instance" ? 1 : 0

  name        = "${local.name_prefix}-nat-sg"
  description = "Allow outbound forwarding from private subnets only; no public ingress"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${local.name_prefix}-nat-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "nat_from_private_https" {
  for_each = var.nat_mode == "instance" ? toset(var.private_subnet_cidrs) : toset([])

  security_group_id = aws_security_group.nat_instance[0].id
  description       = "Allow HTTPS forwarding from private subnet ${each.value}"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = each.value
}

resource "aws_vpc_security_group_ingress_rule" "nat_from_private_http" {
  for_each = var.nat_mode == "instance" ? toset(var.private_subnet_cidrs) : toset([])

  security_group_id = aws_security_group.nat_instance[0].id
  description       = "Allow HTTP forwarding from private subnet ${each.value}"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = each.value
}

resource "aws_vpc_security_group_egress_rule" "nat_https_out" {
  count = var.nat_mode == "instance" ? 1 : 0

  security_group_id = aws_security_group.nat_instance[0].id
  description       = "Allow outbound HTTPS to internet"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "nat_http_out" {
  count = var.nat_mode == "instance" ? 1 : 0

  security_group_id = aws_security_group.nat_instance[0].id
  description       = "Allow outbound HTTP to internet"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}
