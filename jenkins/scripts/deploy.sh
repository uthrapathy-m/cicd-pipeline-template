#!/bin/bash
set -euo pipefail

# ECS deployment script
# Usage: ./deploy.sh --environment [dev|staging|production] --image-tag <tag> --app-name <name> [--cluster <cluster>] [--service <service>] [--rollback]

ENVIRONMENT=""
IMAGE_TAG=""
APP_NAME=""
CLUSTER=""
SERVICE=""
ROLLBACK=false
AWS_REGION="${AWS_REGION:-us-east-1}"

while [[ $# -gt 0 ]]; do
  case $1 in
    --environment)
      ENVIRONMENT="$2"
      shift 2
      ;;
    --image-tag)
      IMAGE_TAG="$2"
      shift 2
      ;;
    --app-name)
      APP_NAME="$2"
      shift 2
      ;;
    --cluster)
      CLUSTER="$2"
      shift 2
      ;;
    --service)
      SERVICE="$2"
      shift 2
      ;;
    --rollback)
      ROLLBACK=true
      shift
      ;;
    *)
      echo "Unknown option: $1"
      exit 1
      ;;
  esac
done

if [ -z "$ENVIRONMENT" ] || [ -z "$IMAGE_TAG" ] || [ -z "$APP_NAME" ]; then
  echo "Error: --environment, --image-tag, and --app-name are required"
  exit 1
fi

# Set defaults
CLUSTER="${CLUSTER:-${ENVIRONMENT}-cluster}"
SERVICE="${SERVICE:-${APP_NAME}-service}"

echo "Deploying to ECS..."
echo "================================================"
echo "Environment: ${ENVIRONMENT}"
echo "Cluster: ${CLUSTER}"
echo "Service: ${SERVICE}"
echo "Image Tag: ${IMAGE_TAG}"
echo "Region: ${AWS_REGION}"

# Check if AWS CLI is installed
if ! command -v aws &> /dev/null; then
  echo "Error: AWS CLI is not installed"
  exit 1
fi

# Get current task definition
echo "Fetching task definition..."
TASK_DEF=$(aws ecs describe-services \
  --cluster "${CLUSTER}" \
  --services "${SERVICE}" \
  --region "${AWS_REGION}" \
  --query 'services[0].taskDefinition' \
  --output text)

if [ -z "$TASK_DEF" ] || [ "$TASK_DEF" = "None" ]; then
  echo "Error: Could not find task definition for service ${SERVICE}"
  exit 1
fi

echo "Current task definition: ${TASK_DEF}"

# Get task definition JSON
aws ecs describe-task-definition \
  --task-definition "${TASK_DEF}" \
  --region "${AWS_REGION}" \
  --query 'taskDefinition' > /tmp/task-def.json

# Update image in task definition
REGISTRY="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
NEW_IMAGE="${REGISTRY}/${APP_NAME}:${IMAGE_TAG}"

sed -i "s|\"image\": \"[^\"]*\"|\"image\": \"${NEW_IMAGE}\"|g" /tmp/task-def.json

# Remove unnecessary fields
jq 'del(.taskDefinitionArn,.revision,.status,.requiresAttributes) | del(.registeredAt,.registeredBy,.deregisteredAt) | del(.lastStatus,.placementConstraints)' /tmp/task-def.json > /tmp/task-def-clean.json

# Register new task definition
echo "Registering new task definition..."
NEW_TASK_DEF=$(aws ecs register-task-definition \
  --cli-input-json file:///tmp/task-def-clean.json \
  --region "${AWS_REGION}" \
  --query 'taskDefinition.taskDefinitionArn' \
  --output text)

echo "New task definition: ${NEW_TASK_DEF}"

# Update service with new task definition
echo "Updating service..."
if [ "$ROLLBACK" = true ]; then
  aws ecs update-service \
    --cluster "${CLUSTER}" \
    --service "${SERVICE}" \
    --task-definition "${NEW_TASK_DEF}" \
    --force-new-deployment \
    --region "${AWS_REGION}" \
    --force || true
  echo "Rollback initiated"
else
  aws ecs update-service \
    --cluster "${CLUSTER}" \
    --service "${SERVICE}" \
    --task-definition "${NEW_TASK_DEF}" \
    --force-new-deployment \
    --region "${AWS_REGION}"
fi

echo "================================================"
echo "✅ Deployment completed"
echo "Monitor deployment with:"
echo "aws ecs describe-services --cluster ${CLUSTER} --services ${SERVICE} --region ${AWS_REGION}"
