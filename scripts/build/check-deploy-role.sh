#!/usr/bin/env bash
# scripts/build/check-deploy-role.sh
#
# Stop a deploy whose configured AWS role is missing or is not this bot's
# deploy role in the account that holds the bot's images. Runs before
# anything is built or signed in.
#
# Required env:
#   DEPLOY_ROLE_ARN : the role the workflow is about to assume
#   ECR_REPOSITORY_URI: full ECR URI, <account>.dkr.ecr.<region>.amazonaws.com/<repo>

set -euo pipefail

# RoleName of GhaDeployRole in infrastructure/bootstrap.yaml, whose prefix is
# the bootstrap stack's name.
EXPECTED_ROLE_NAME="discord-bot-bootstrap-gha-deploy-role"

if [[ -z "${DEPLOY_ROLE_ARN:-}" ]]; then
  echo "ERROR: AWS_DEPLOY_ROLE_ARN is not set on the production environment" >&2
  exit 1
fi

: "${ECR_REPOSITORY_URI:?must be set}"
EXPECTED_ARN="arn:aws:iam::${ECR_REPOSITORY_URI%%.*}:role/${EXPECTED_ROLE_NAME}"

if [[ "$DEPLOY_ROLE_ARN" != "$EXPECTED_ARN" ]]; then
  echo "ERROR: AWS_DEPLOY_ROLE_ARN is not $EXPECTED_ROLE_NAME in the ECR repository's account" >&2
  exit 1
fi

echo "Deploy role: $EXPECTED_ROLE_NAME"
