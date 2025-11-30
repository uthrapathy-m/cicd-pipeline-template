#!/bin/bash
set -euo pipefail

# Security scanning script using Trivy
# Usage: ./security-scan.sh --scan-type [container|dependency] [--image <image>] [--fail-high|--fail-critical]

SCAN_TYPE="container"
IMAGE=""
FAIL_LEVEL="medium"

while [[ $# -gt 0 ]]; do
  case $1 in
    --scan-type)
      SCAN_TYPE="$2"
      shift 2
      ;;
    --image)
      IMAGE="$2"
      shift 2
      ;;
    --fail-high)
      FAIL_LEVEL="high"
      shift
      ;;
    --fail-critical)
      FAIL_LEVEL="critical"
      shift
      ;;
    *)
      echo "Unknown option: $1"
      exit 1
      ;;
  esac
done

echo "Running security scan (${SCAN_TYPE})..."
echo "================================================"

if ! command -v trivy &> /dev/null; then
  echo "Installing Trivy..."
  curl -sfL https://raw.githubusercontent.com/aquasecurity/trivy/main/contrib/install.sh | sh -s -- -b /usr/local/bin
fi

SCAN_REPORT_FILE="trivy-${SCAN_TYPE}-report.json"

case $SCAN_TYPE in
  container)
    if [ -z "$IMAGE" ]; then
      echo "Error: --image is required for container scan"
      exit 1
    fi
    echo "Scanning container image: ${IMAGE}"
    trivy image \
      --severity CRITICAL,HIGH,MEDIUM \
      --format json \
      --output "${SCAN_REPORT_FILE}" \
      "${IMAGE}" || true

    # Check for critical vulnerabilities
    CRITICAL_COUNT=$(grep -c '"Severity":"CRITICAL"' "${SCAN_REPORT_FILE}" || echo 0)
    if [ "$CRITICAL_COUNT" -gt 0 ]; then
      echo "⚠️  Found ${CRITICAL_COUNT} critical vulnerabilities"
      if [ "$FAIL_LEVEL" = "critical" ]; then
        exit 1
      fi
    fi
    ;;

  dependency)
    echo "Scanning dependencies..."
    trivy fs . \
      --severity CRITICAL,HIGH,MEDIUM \
      --skip-db-update \
      --format json \
      --output "${SCAN_REPORT_FILE}" || true

    # Check for high/critical vulnerabilities
    CRITICAL_COUNT=$(grep -c '"Severity":"CRITICAL"' "${SCAN_REPORT_FILE}" || echo 0)
    HIGH_COUNT=$(grep -c '"Severity":"HIGH"' "${SCAN_REPORT_FILE}" || echo 0)

    if [ "$CRITICAL_COUNT" -gt 0 ] || ([ "$FAIL_LEVEL" = "high" ] && [ "$HIGH_COUNT" -gt 0 ]); then
      echo "⚠️  Found vulnerabilities - Critical: ${CRITICAL_COUNT}, High: ${HIGH_COUNT}"
      if [ "$FAIL_LEVEL" = "critical" ] && [ "$CRITICAL_COUNT" -gt 0 ]; then
        exit 1
      elif [ "$FAIL_LEVEL" = "high" ] && [ "$HIGH_COUNT" -gt 0 ]; then
        exit 1
      fi
    fi
    ;;

  *)
    echo "Unknown scan type: $SCAN_TYPE"
    exit 1
    ;;
esac

echo "================================================"
echo "✅ Security scan completed"
echo "Report saved: ${SCAN_REPORT_FILE}"
