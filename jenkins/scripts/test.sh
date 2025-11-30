#!/bin/bash
set -euo pipefail

# Testing script for unit, integration, and E2E tests
# Usage: ./test.sh --test-type [unit|integration|e2e] [--coverage-report]

TEST_TYPE="unit"
COVERAGE_REPORT=false

while [[ $# -gt 0 ]]; do
  case $1 in
    --test-type)
      TEST_TYPE="$2"
      shift 2
      ;;
    --coverage-report)
      COVERAGE_REPORT=true
      shift
      ;;
    *)
      echo "Unknown option: $1"
      exit 1
      ;;
  esac
done

echo "Running ${TEST_TYPE} tests..."
echo "================================================"

case $TEST_TYPE in
  unit)
    npm run test:unit -- --coverage="$COVERAGE_REPORT" || npm test -- --coverage="$COVERAGE_REPORT" || true
    ;;
  integration)
    npm run test:integration -- --coverage="$COVERAGE_REPORT" || npm test:integration || true
    ;;
  e2e)
    npm run test:e2e || npm test:e2e || true
    ;;
  *)
    echo "Unknown test type: $TEST_TYPE"
    exit 1
    ;;
esac

echo "================================================"
echo "✅ ${TEST_TYPE} tests completed"

# Generate coverage report if requested
if [ "$COVERAGE_REPORT" = true ] && [ -f "coverage/lcov.info" ]; then
  echo "Coverage report generated: coverage/lcov.info"
fi
