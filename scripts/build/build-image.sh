#!/usr/bin/env bash
# scripts/build/build-image.sh
#
# Build Dockerfile.ecs into the local Docker image store, tagged for ECR as
# main-<short-sha>. Needs no AWS credentials, so CI runs it before signing in:
# the build installs dependencies and must not share a session with AWS.
#
# Required env:
#   ECR_REPOSITORY_URI : full ECR URI, e.g.
#                         123456789012.dkr.ecr.us-east-1.amazonaws.com/foo/bar
#
# Optional env:
#   GIT_SHA            : full git SHA (default: HEAD)
#   DOCKERFILE         : path to Dockerfile (default: Dockerfile.ecs)
#   PLATFORM           : target platform (default: linux/amd64; EC2 instances
#                         we use are x86_64)
#
# Prints the image name on its last line and, in GitHub Actions, sets the
# step output `image`. Run from the repo root (so the build context is correct).

set -euo pipefail

: "${ECR_REPOSITORY_URI:?must be set}"
DOCKERFILE="${DOCKERFILE:-Dockerfile.ecs}"
PLATFORM="${PLATFORM:-linux/amd64}"
GIT_SHA="${GIT_SHA:-$(git rev-parse HEAD)}"
IMAGE="${ECR_REPOSITORY_URI}:main-${GIT_SHA:0:7}"

if [[ ! -f "$DOCKERFILE" ]]; then
  echo "ERROR: $DOCKERFILE not found in $(pwd)" >&2
  exit 1
fi

# --provenance=false keeps the pushed artifact a single image manifest, so its
# digest names the image itself.
docker buildx build \
  --platform "$PLATFORM" \
  --file "$DOCKERFILE" \
  --tag "$IMAGE" \
  --provenance=false \
  --load \
  .

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  echo "image=$IMAGE" >> "$GITHUB_OUTPUT"
fi
echo "$IMAGE"
