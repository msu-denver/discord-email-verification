#!/usr/bin/env bash
# scripts/build/check-deploy-role.sh
#
# Stop a deploy whose configured AWS role is missing or is not this bot's
# deploy role. Runs before anything is built or signed in.
#
# Required env:
#   DEPLOY_ROLE_ARN : the role the workflow is about to assume

set -euo pipefail

# RoleName of GhaDeployRole in infrastructure/bootstrap.yaml, whose prefix is
# the bootstrap stack's name.
EXPECTED_ROLE_NAME="discord-bot-bootstrap-gha-deploy-role"

if [[ -z "${DEPLOY_ROLE_ARN:-}" ]]; then
  echo "ERROR: AWS_DEPLOY_ROLE_ARN is not set on the production environment" >&2
  exit 1
fi

if [[ ! "$DEPLOY_ROLE_ARN" =~ ^arn:aws:iam::[0-9]{12}:role/${EXPECTED_ROLE_NAME}$ ]]; then
  echo "ERROR: AWS_DEPLOY_ROLE_ARN is not the role $EXPECTED_ROLE_NAME" >&2
  exit 1
fi

echo "Deploy role: $EXPECTED_ROLE_NAME"
