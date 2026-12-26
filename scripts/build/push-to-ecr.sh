#!/usr/bin/env bash
# scripts/build/push-to-ecr.sh
#
# Push an image built by build-image.sh to ECR and report its digest, read
# from Docker's local record of the image. Tags in the repository are mutable,
# so deploys name the image by this digest. Log in first with aws-cli-login.sh.
#
# Required env:
#   IMAGE : the image name build-image.sh printed, <ecr-uri>:main-<short-sha>
#
# Prints <tag>@<digest> on its last line and, in GitHub Actions, sets the step
# output `image_ref`. deploy-to-ec2.sh takes that value as IMAGE_REF.

set -euo pipefail

: "${IMAGE:?must be set}"
REPOSITORY="${IMAGE%:*}"
TAG="${IMAGE##*:}"

docker push "$IMAGE"

DIGEST=$(docker image inspect "$IMAGE" --format '{{range .RepoDigests}}{{println .}}{{end}}' \
  | awk -F@ -v repo="$REPOSITORY" '$1 == repo && !found { print $2; found = 1 }')

if [[ ! "$DIGEST" =~ ^sha256:[0-9a-f]{64}$ ]]; then
  echo "ERROR: no digest found for $IMAGE after the push" >&2
  exit 1
fi

IMAGE_REF="${TAG}@${DIGEST}"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  echo "image_ref=$IMAGE_REF" >> "$GITHUB_OUTPUT"
fi
echo "$IMAGE_REF"
