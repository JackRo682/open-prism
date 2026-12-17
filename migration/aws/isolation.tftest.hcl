mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = { names = ["ap-northeast-2a","ap-northeast-2c"] }
  }
  mock_data "aws_ecr_image" {
    defaults = { image_digest = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" }
  }
}
variables {
  tester = "192.0.2.4/32"
  certificate_arn = "arn:aws:acm:ap-northeast-2:111111111111:certificate/11111111-1111-4111-8111-111111111111"
  release = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
}
run "reject_public_access" {
  command = plan
  variables { tester = "0.0.0.0/0" }
  expect_failures = [var.tester]
}
run "preview" {
  command = plan
  assert {
    condition = length(aws_db_instance.restore) == 0 && !aws_ecs_service.web.network_configuration[0].assign_public_ip
    error_message = "기본 비용 및 사설 네트워크 정책 위반"
  }
  assert {
    condition = aws_lb_listener.https.default_action[0].type == "fixed-response" && aws_lb_listener.https.default_action[0].fixed_response[0].status_code == "403" && alltrue([for c in aws_lb_listener_rule.preview.condition : alltrue([for m in c.http_request_method : toset(m.values) == toset(["GET","HEAD"])])]) && length(flatten([for c in aws_lb_listener_rule.preview.condition : c.http_request_method[*].values])) > 0
    error_message = "명시한 읽기 경로만 허용해야 합니다."
  }
}
run "isolated_database" {
  command = plan
  variables { enable_restore = true }
  assert {
    condition = !aws_db_instance.restore[0].publicly_accessible && aws_db_instance.restore[0].storage_encrypted && aws_db_instance.restore[0].deletion_protection && local.links.restore.source == "restore" && local.links.restore.port == 5432
    error_message = "복원 DB의 격리 및 보존 설정을 확인하세요."
  }
}
