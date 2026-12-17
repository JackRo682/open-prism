#!/usr/bin/env bash
# 승인된 격리 계정에서만 수동으로 사용. 운영 DNS 및 데이터에 접근하지 않는다.
set -euo pipefail
export AWS_DEFAULT_REGION=ap-northeast-2
: "${STAGING_ACCOUNT:?}" "${TF_VAR_tester:?}" "${TF_VAR_certificate_arn:?}"
test "$(aws sts get-caller-identity --query Account --output text)" = "$STAGING_ACCOUNT"
test -z "$(git status --porcelain)"
export TF_VAR_release=$(git rev-parse HEAD)
tf(){ terraform -chdir=migration/aws "$@"; }
tf init
tf validate
tf apply -target=aws_ecr_repository.web
repo=$(tf output -raw ecr)
registry=${repo%/*}
aws ecr get-login-password | docker login --username AWS --password-stdin "$registry"
trap 'docker logout "$registry" >/dev/null' EXIT
if ! aws ecr describe-images --repository-name "${repo##*/}" --image-ids imageTag="$TF_VAR_release" >/dev/null 2>&1; then
  git archive --format=tar HEAD | docker build --platform linux/amd64 -t "$repo:$TF_VAR_release" -f migration/aws/Dockerfile -
  docker push "$repo:$TF_VAR_release"
fi
tf apply
tf output -raw endpoint
