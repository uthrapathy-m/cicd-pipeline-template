# GitHub Actions Setup Guide

Complete guide for setting up GitHub Actions workflows for the CI/CD pipeline.

## Overview

The template includes two main workflows:
- **CI Pipeline**: Runs on every push and PR
- **Deploy to Production**: Runs after successful CI pipeline on main branch

## Prerequisites

- GitHub repository with Actions enabled
- AWS account for deployments
- SonarCloud account (optional but recommended)
- Slack workspace (optional for notifications)

## Step 1: Create Repository Secrets

Navigate to **Settings > Secrets and variables > Actions** and create the following secrets:

### Docker Registry Credentials
```
DOCKER_REGISTRY_USERNAME
DOCKER_REGISTRY_PASSWORD
DOCKER_REGISTRY_URL
```

### AWS Credentials
```
AWS_ACCOUNT_ID=123456789012
AWS_ROLE_TO_ASSUME=arn:aws:iam::123456789012:role/github-actions-role
```

### SonarCloud (Optional)
```
SONAR_TOKEN=your_sonarcloud_token
SONAR_PROJECT_KEY=your_project_key
SONAR_ORG=your_organization
```

### Slack Notifications (Optional)
```
SLACK_WEBHOOK=https://hooks.slack.com/services/YOUR/WEBHOOK/URL
```

## Step 2: Configure AWS IAM Role

Create an IAM role that GitHub Actions can assume using OIDC.

### Create OIDC Provider

```bash
aws iam create-open-id-connect-provider \
  --url https://token.actions.githubusercontent.com \
  --client-id-list sts.amazonaws.com \
  --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1
```

### Create IAM Role for GitHub Actions

```bash
# Create trust relationship JSON
cat > trust-policy.json << 'EOF'
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::ACCOUNT_ID:oidc-provider/token.actions.githubusercontent.com"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "token.actions.githubusercontent.com:aud": "sts.amazonaws.com"
        },
        "StringLike": {
          "token.actions.githubusercontent.com:sub": "repo:GITHUB_ORG/REPO_NAME:*"
        }
      }
    }
  ]
}
EOF

# Create role
aws iam create-role \
  --role-name github-actions-role \
  --assume-role-policy-document file://trust-policy.json
```

### Attach Required Policies

```bash
# ECR Access
aws iam attach-role-policy \
  --role-name github-actions-role \
  --policy-arn arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPowerUser

# ECS Access
aws iam attach-role-policy \
  --role-name github-actions-role \
  --policy-arn arn:aws:iam::aws:policy/AmazonECS_FullAccess

# CloudWatch Logs
aws iam attach-role-policy \
  --role-name github-actions-role \
  --policy-arn arn:aws:iam::aws:policy/CloudWatchLogsFullAccess
```

## Step 3: Configure SonarCloud (Optional)

1. Go to [SonarCloud](https://sonarcloud.io)
2. Sign in with GitHub
3. Create an organization
4. Create a project
5. Generate token
6. Add to GitHub secrets as `SONAR_TOKEN`

## Step 4: Configure Slack Webhook (Optional)

1. Go to Slack App Management
2. Create new app
3. Enable Incoming Webhooks
4. Create new webhook
5. Copy webhook URL to GitHub secrets as `SLACK_WEBHOOK`

## Step 5: Update Workflow Files

Update `.github/workflows/ci-pipeline.yml` with your values:

```yaml
env:
  REGISTRY: ghcr.io
  IMAGE_NAME: ${{ github.repository }}  # owner/repo-name
```

## Step 6: Configure Branch Protection

1. Go to **Settings > Branches**
2. Add rule for `main` branch
3. Require status checks to pass:
   - `build`
   - `test-unit`
   - `test-integration`
   - `code-quality`
   - `security-scan-container`
   - `security-scan-dependencies`

4. Require approvals before merging

## Step 7: Test the Workflows

### Trigger CI Pipeline
```bash
# Create feature branch
git checkout -b feature/test

# Make a change
echo "test" > test.txt

# Commit and push
git add .
git commit -m "test: trigger workflow"
git push origin feature/test

# Create pull request
gh pr create --title "Test workflow"

# Check Actions tab for workflow execution
```

### Monitor Workflow

Click on "Actions" tab to view:
- Workflow runs
- Job logs
- Test results
- Code coverage

## Workflow Structure

### CI Pipeline Stages

1. **checkout-and-setup**: Extract version info
2. **build**: Build Docker image
3. **test-unit**: Run unit tests
4. **test-integration**: Run integration tests
5. **code-quality**: SonarCloud analysis
6. **security-scan-container**: Trivy container scan
7. **security-scan-dependencies**: Dependency check
8. **sast-analysis**: SAST security analysis
9. **deploy-staging**: Deploy to staging (on develop)
10. **deploy-production**: Deploy to production (on main)
11. **health-check**: Verify deployment
12. **notify**: Send notifications

### Deploy Production Stages

1. **validate**: Check CI success
2. **deploy**: Update ECS service
3. **health-check**: Verify deployment
4. **rollback**: Automatic rollback on failure
5. **notify**: Send results

## Environment Variables

Configure per-environment variables in workflow files:

```yaml
env:
  AWS_REGION: us-east-1
  ECS_CLUSTER: production-cluster
  ECS_SERVICE: my-app-service
```

## Handling Failures

### Failed CI Pipeline
- PR cannot be merged
- View logs in Actions tab
- Fix issues locally and push again

### Failed Deployment
- Service rolls back to previous version
- Slack notification sent (if configured)
- Review logs in CloudWatch

### Failed Security Scan
- Build fails if critical vulnerabilities found
- View Trivy report in Actions tab
- Update dependencies or suppress false positives

## Performance Optimization

### Caching
Workflows use caching for:
- Docker layers
- npm dependencies
- Build artifacts

### Parallelization
Jobs run in parallel:
- test-unit and test-integration
- security-scan-container and security-scan-dependencies

## Customization

### Add New Job
```yaml
new-job:
  runs-on: ubuntu-latest
  steps:
    - uses: actions/checkout@v4
    - run: echo "New job"
```

### Add New Deployment Environment
```yaml
deploy-custom:
  if: github.ref == 'refs/heads/custom-branch'
  needs: [test-unit, code-quality]
  runs-on: ubuntu-latest
  environment: custom
  steps:
    # Add deployment steps
```

### Configure Matrix Builds
```yaml
test:
  strategy:
    matrix:
      node-version: [16, 18, 20]
  runs-on: ubuntu-latest
  steps:
    - uses: actions/setup-node@v4
      with:
        node-version: ${{ matrix.node-version }}
```

## Troubleshooting

### Workflow not triggered
- Check branch protection rules
- Verify file paths (`.github/workflows/*.yml`)
- Check event triggers (push, pull_request)

### Authentication failures
- Verify secrets are set correctly
- Check IAM role trust relationship
- Verify token expiration

### Deployment failures
- Check CloudWatch logs
- Verify ECS service configuration
- Check health check endpoint

### SonarCloud issues
- Verify token is correct
- Check project key matches
- Ensure LCOV report is generated

## See Also

- [CI/CD Pipeline Template README](../README.md)
- [AWS Deployment Guide](AWS_DEPLOYMENT.md)
- [Troubleshooting Guide](TROUBLESHOOTING.md)
