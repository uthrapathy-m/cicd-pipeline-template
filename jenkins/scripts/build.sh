#!/bin/bash
set -euo pipefail

# Docker image build script
# Usage: ./build.sh --image-name <name> --image-tag <tag> [--registry <registry>]

IMAGE_NAME=""
IMAGE_TAG="latest"
REGISTRY=""

while [[ $# -gt 0 ]]; do
  case $1 in
    --image-name)
      IMAGE_NAME="$2"
      shift 2
      ;;
    --image-tag)
      IMAGE_TAG="$2"
      shift 2
      ;;
    --registry)
      REGISTRY="$2"
      shift 2
      ;;
    *)
      echo "Unknown option: $1"
      exit 1
      ;;
  esac
done

if [ -z "$IMAGE_NAME" ]; then
  echo "Error: --image-name is required"
  exit 1
fi

FULL_IMAGE_NAME="${REGISTRY:+$REGISTRY/}${IMAGE_NAME}"
FULL_IMAGE_TAG="${FULL_IMAGE_NAME}:${IMAGE_TAG}"

echo "Building Docker image: ${FULL_IMAGE_TAG}"
echo "================================================"

# Build the Docker image
docker build \
  --file docker/Dockerfile \
  --tag "${FULL_IMAGE_TAG}" \
  --build-arg BUILD_DATE="$(date -u +'%Y-%m-%dT%H:%M:%SZ')" \
  --build-arg VCS_REF="$(git rev-parse --short HEAD)" \
  --build-arg VERSION="${IMAGE_TAG}" \
  .

echo "✅ Docker image built successfully"
echo "Image: ${FULL_IMAGE_TAG}"

# Run security scan on the image
if command -v trivy &> /dev/null; then
  echo ""
  echo "Running Trivy security scan..."
  trivy image "${FULL_IMAGE_TAG}" || true
fi

echo "================================================"
echo "Build completed successfully!"
