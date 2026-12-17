terraform {
  required_version = ">= 1.7"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 5.100" }
  }
}
provider "aws" {
  region = "ap-northeast-2"
  default_tags { tags = { Project = local.name, Environment = "staging" } }
}
locals {
  name = "openprism-stage"
  cidr = "10.83"
}
variable "tester" {
  type = string
  validation {
    condition = can(cidrnetmask(var.tester)) && endswith(var.tester, "/32")
    error_message = "테스트 담당자 공인 IPv4 /32만 지정하세요."
  }
}
variable "certificate_arn" { type = string }
variable "release" {
  type = string
  validation {
    condition = can(regex("^[a-f0-9]{40}$", var.release))
    error_message = "커밋 SHA 40자만 허용합니다."
  }
}
variable "enable_restore" {
  type = bool
  default = false
}
data "aws_availability_zones" "az" { state = "available" }
resource "aws_vpc" "this" {
  cidr_block = "${local.cidr}.0.0/16"
  enable_dns_hostnames = true
}
resource "aws_subnet" "zone" {
  count = 6
  vpc_id = aws_vpc.this.id
  availability_zone = data.aws_availability_zones.az.names[count.index % 2]
  cidr_block = "${local.cidr}.${count.index}.0/24"
}
resource "aws_internet_gateway" "edge" { vpc_id = aws_vpc.this.id }
resource "aws_eip" "nat" { domain = "vpc" }
resource "aws_nat_gateway" "egress" {
  allocation_id = aws_eip.nat.id
  subnet_id = aws_subnet.zone[0].id
  depends_on = [aws_internet_gateway.edge]
}
resource "aws_route_table" "edge" {
  vpc_id = aws_vpc.this.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.edge.id
  }
}
resource "aws_route_table" "app" {
  vpc_id = aws_vpc.this.id
  route {
    cidr_block = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.egress.id
  }
}
resource "aws_route_table_association" "routes" {
  count = 4
  subnet_id = aws_subnet.zone[count.index].id
  route_table_id = count.index < 2 ? aws_route_table.edge.id : aws_route_table.app.id
}
resource "aws_security_group" "sg" {
  for_each = toset(["alb","app","restore","db"])
  vpc_id = aws_vpc.this.id
  name_prefix = "${local.name}-${each.key}-"
}
resource "aws_vpc_security_group_ingress_rule" "test" {
  security_group_id = aws_security_group.sg["alb"].id
  ip_protocol = "tcp"
  from_port = 443
  to_port = 443
  cidr_ipv4 = var.tester
}
locals {
  links = {
    http = { source="alb", dest="app", port=3000 }
    restore = { source="restore", dest="db", port=5432 }
  }
}
resource "aws_vpc_security_group_ingress_rule" "links" {
  for_each = local.links
  security_group_id = aws_security_group.sg[each.value.dest].id
  referenced_security_group_id = aws_security_group.sg[each.value.source].id
  ip_protocol = "tcp"
  from_port = each.value.port
  to_port = each.value.port
}
resource "aws_vpc_security_group_egress_rule" "links" {
  for_each = local.links
  security_group_id = aws_security_group.sg[each.value.source].id
  referenced_security_group_id = aws_security_group.sg[each.value.dest].id
  ip_protocol = "tcp"
  from_port = each.value.port
  to_port = each.value.port
}
resource "aws_vpc_security_group_egress_rule" "https" {
  for_each = toset(["app","restore"])
  security_group_id = aws_security_group.sg[each.key].id
  ip_protocol = "tcp"
  from_port = 443
  to_port = 443
  cidr_ipv4 = "0.0.0.0/0"
}
resource "aws_db_subnet_group" "isolated" {
  subnet_ids = slice(aws_subnet.zone[*].id,4,6)
}
resource "aws_db_instance" "restore" {
  count = var.enable_restore ? 1 : 0
  identifier = local.name
  db_name = "rehearsal"
  username = "stage_owner"
  manage_master_user_password = true
  db_subnet_group_name = aws_db_subnet_group.isolated.name
  vpc_security_group_ids = [aws_security_group.sg["db"].id]
  engine = "postgres"
  engine_version = "16"
  instance_class = "db.t4g.micro"
  allocated_storage = 20
  storage_encrypted = true
  publicly_accessible = false
  deletion_protection = true
  backup_retention_period = 7
  final_snapshot_identifier = "${local.name}-final-${substr(var.release,0,12)}"
}
resource "aws_lb" "web" {
  name = local.name
  subnets = slice(aws_subnet.zone[*].id,0,2)
  security_groups = [aws_security_group.sg["alb"].id]
  depends_on = [aws_route_table_association.routes]
}
resource "aws_lb_target_group" "web" {
  name = local.name
  target_type = "ip"
  vpc_id = aws_vpc.this.id
  port = 3000
  protocol = "HTTP"
  health_check {
    path = "/"
    matcher = "200"
  }
}
resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.web.arn
  certificate_arn = var.certificate_arn
  port = 443
  protocol = "HTTPS"
  ssl_policy = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  default_action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      status_code = "403"
    }
  }
}
resource "aws_lb_listener_rule" "preview" {
  listener_arn = aws_lb_listener.https.arn
  priority = 10
  action {
    type = "forward"
    target_group_arn = aws_lb_target_group.web.arn
  }
  condition {
    http_request_method { values = ["GET","HEAD"] }
  }
  condition {
    path_pattern { values = ["/","/_next/static/*"] }
  }
}
resource "aws_ecr_repository" "web" {
  name = local.name
  image_tag_mutability = "IMMUTABLE"
  image_scanning_configuration { scan_on_push = true }
}
data "aws_ecr_image" "release" {
  repository_name = aws_ecr_repository.web.name
  image_tag = var.release
}
resource "aws_ecs_cluster" "this" { name = local.name }
resource "aws_cloudwatch_log_group" "web" {
  name = "/ecs/${local.name}"
  retention_in_days = 14
}
resource "aws_iam_role" "pull" {
  name_prefix = local.name
  assume_role_policy = jsonencode({Version="2012-10-17",Statement=[{
    Effect="Allow",Action="sts:AssumeRole",Principal={Service="ecs-tasks.amazonaws.com"}
  }]})
}
resource "aws_iam_role_policy" "pull" {
  role = aws_iam_role.pull.id
  policy = jsonencode({Version="2012-10-17",Statement=[
    {Effect="Allow",Action="ecr:GetAuthorizationToken",Resource="*"},
    {Effect="Allow",Action=["ecr:GetDownloadUrlForLayer","ecr:BatchGetImage","ecr:BatchCheckLayerAvailability"],Resource=aws_ecr_repository.web.arn},
    {Effect="Allow",Action=["logs:CreateLogStream","logs:PutLogEvents"],Resource="${aws_cloudwatch_log_group.web.arn}:*"}
  ]})
}
resource "aws_ecs_task_definition" "web" {
  family = local.name
  network_mode = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu = "512"
  memory = "1024"
  execution_role_arn = aws_iam_role.pull.arn
  container_definitions = jsonencode([{
    name="web",image="${aws_ecr_repository.web.repository_url}@${data.aws_ecr_image.release.image_digest}",
    essential=true,portMappings=[{containerPort=3000}],
    environment=[{name="VERCEL_GIT_COMMIT_SHA",value=var.release}],
    logConfiguration={logDriver="awslogs",options={
      awslogs-group=aws_cloudwatch_log_group.web.name,awslogs-region="ap-northeast-2",awslogs-stream-prefix="web"
    }}
  }])
}
resource "aws_ecs_service" "web" {
  name = local.name
  cluster = aws_ecs_cluster.this.id
  task_definition = aws_ecs_task_definition.web.arn
  launch_type = "FARGATE"
  desired_count = 1
  wait_for_steady_state = true
  deployment_circuit_breaker {
    enable = true
    rollback = true
  }
  network_configuration {
    subnets = slice(aws_subnet.zone[*].id,2,4)
    security_groups = [aws_security_group.sg["app"].id]
    assign_public_ip = false
  }
  load_balancer {
    target_group_arn = aws_lb_target_group.web.arn
    container_name = "web"
    container_port = 3000
  }
  depends_on = [aws_lb_listener_rule.preview,aws_iam_role_policy.pull,aws_vpc_security_group_egress_rule.https]
}
output "ecr" { value = aws_ecr_repository.web.repository_url }
output "endpoint" { value = aws_lb.web.dns_name }
output "restore_host" { value = try(aws_db_instance.restore[0].address,null) }
