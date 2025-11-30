#!/bin/bash
set -euo pipefail

# Health check script for post-deployment verification
# Usage: ./health-check.sh --environment [dev|staging|production] --app-name <name> [--max-retries 30] [--retry-interval 10]

ENVIRONMENT=""
APP_NAME=""
MAX_RETRIES=30
RETRY_INTERVAL=10
HEALTH_CHECK_URL=""

while [[ $# -gt 0 ]]; do
  case $1 in
    --environment)
      ENVIRONMENT="$2"
      shift 2
      ;;
    --app-name)
      APP_NAME="$2"
      shift 2
      ;;
    --max-retries)
      MAX_RETRIES="$2"
      shift 2
      ;;
    --retry-interval)
      RETRY_INTERVAL="$2"
      shift 2
      ;;
    *)
      echo "Unknown option: $1"
      exit 1
      ;;
  esac
done

if [ -z "$ENVIRONMENT" ] || [ -z "$APP_NAME" ]; then
  echo "Error: --environment and --app-name are required"
  exit 1
fi

# Set health check URL based on environment
case $ENVIRONMENT in
  dev)
    HEALTH_CHECK_URL="http://localhost:3000/health"
    ;;
  staging)
    HEALTH_CHECK_URL="https://staging-${APP_NAME}.example.com/health"
    ;;
  production)
    HEALTH_CHECK_URL="https://${APP_NAME}.example.com/health"
    ;;
  *)
    echo "Unknown environment: $ENVIRONMENT"
    exit 1
    ;;
esac

echo "Running health checks..."
echo "================================================"
echo "Environment: ${ENVIRONMENT}"
echo "Application: ${APP_NAME}"
echo "Health Check URL: ${HEALTH_CHECK_URL}"
echo "Max Retries: ${MAX_RETRIES}"
echo "Retry Interval: ${RETRY_INTERVAL}s"

RETRY_COUNT=0
SUCCESS=false

while [ $RETRY_COUNT -lt $MAX_RETRIES ]; do
  RETRY_COUNT=$((RETRY_COUNT + 1))
  echo -n "Attempt ${RETRY_COUNT}/${MAX_RETRIES}: "

  if curl -sf "${HEALTH_CHECK_URL}" > /dev/null 2>&1; then
    echo "✅ Health check passed"
    SUCCESS=true
    break
  else
    echo "⏳ Waiting..."
    sleep $RETRY_INTERVAL
  fi
done

echo "================================================"

if [ "$SUCCESS" = true ]; then
  echo "✅ Deployment health check successful"
  exit 0
else
  echo "❌ Deployment health check failed after ${MAX_RETRIES} attempts"
  exit 1
fi
