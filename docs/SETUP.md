# Initial Setup Guide

This guide walks you through the initial setup of the CI/CD Pipeline Template.

## Prerequisites

### System Requirements
- Docker & Docker Compose 2.0+
- Git 2.30+
- Node.js 18+ (for running locally)
- AWS CLI v2 (for AWS deployments)
- Jenkins 2.387+ (if using Jenkins) OR GitHub Actions (if using GitHub)

### AWS Account
- AWS Account with appropriate permissions
- IAM user with ECR, ECS, CloudWatch, and Secrets Manager access
- VPC with at least 2 subnets in different availability zones

### Third-Party Services
- GitHub account (for hosting repository)
- SonarQube instance (local or cloud)
- DockerHub or AWS ECR account

## Step 1: Clone the Repository

```bash
git clone https://github.com/yourusername/cicd-pipeline-template.git
cd cicd-pipeline-template
```

## Step 2: Configure Environment Variables

```bash
# Copy the example env file
cp config/.env.example config/.env

# Edit with your settings
nano config/.env
```

### Required Environment Variables

```bash
# Application
APP_NAME=my-app
APP_ENV=production
LOG_LEVEL=info

# Docker Registry
DOCKER_REGISTRY=ghcr.io/yourusername
AWS_ACCOUNT_ID=123456789012
AWS_REGION=us-east-1

# GitHub
GITHUB_TOKEN=your_github_personal_token
GITHUB_REPO=yourusername/cicd-pipeline-template

# SonarQube
SONAR_HOST_URL=https://sonarqube.example.com
SONAR_PROJECT_KEY=my-app
SONAR_TOKEN=your_sonarqube_token

# Jenkins (if using Jenkins)
JENKINS_URL=https://jenkins.example.com
JENKINS_TOKEN=your_jenkins_token
```

## Step 3: Local Development Setup

### Using Docker Compose

```bash
# Start all services
docker-compose -f docker/docker-compose.yml up -d

# View logs
docker-compose -f docker/docker-compose.yml logs -f app

# Stop services
docker-compose -f docker/docker-compose.yml down
```

### Without Docker

```bash
# Install Node.js dependencies
npm install

# Set up database
npm run db:migrate

# Start application
npm start

# Run tests
npm test
```

## Step 4: Make Scripts Executable

```bash
chmod +x jenkins/scripts/*.sh
```

## Step 5: Run Local Tests

```bash
# Unit tests
./jenkins/scripts/test.sh --test-type unit --coverage-report

# Integration tests
./jenkins/scripts/test.sh --test-type integration

# Build Docker image
./jenkins/scripts/build.sh --image-name my-app --image-tag local
```

## Step 6: Choose Your CI/CD Platform

### Option A: GitHub Actions (Recommended for GitHub)

```bash
# Push to GitHub to trigger workflows
git push origin main

# View workflow runs in GitHub Actions tab
# Configure secrets in Settings > Secrets and variables > Actions
```

See [GITHUB_ACTIONS_SETUP.md](GITHUB_ACTIONS_SETUP.md) for detailed configuration.

### Option B: Jenkins

```bash
# Start Jenkins with Docker Compose
docker-compose -f docker/docker-compose.yml up jenkins

# Access at http://localhost:8080
# Use the setup wizard to configure Jenkins
```

See [JENKINS_SETUP.md](JENKINS_SETUP.md) for detailed configuration.

## Step 7: Configure AWS Infrastructure

```bash
# Deploy CloudFormation stack
aws cloudformation create-stack \
  --stack-name my-app-infrastructure \
  --template-body file://aws/cloudformation-template.yml \
  --capabilities CAPABILITY_NAMED_IAM \
  --region us-east-1

# Wait for stack creation to complete
aws cloudformation wait stack-create-complete \
  --stack-name my-app-infrastructure \
  --region us-east-1
```

See [AWS_DEPLOYMENT.md](AWS_DEPLOYMENT.md) for detailed AWS setup.

## Step 8: Set Up Pipeline Credentials

### GitHub Actions

1. Go to Settings > Secrets and variables > Actions
2. Add the following secrets:
   - `DOCKER_USERNAME`: Your Docker registry username
   - `DOCKER_PASSWORD`: Your Docker registry password
   - `AWS_ACCOUNT_ID`: Your AWS account ID
   - `AWS_ROLE_TO_ASSUME`: IAM role for GitHub Actions
   - `SONAR_TOKEN`: SonarQube authentication token
   - `SLACK_WEBHOOK`: (Optional) Slack webhook for notifications

### Jenkins

1. Go to Manage Jenkins > Manage Credentials
2. Create credentials for:
   - Docker registry
   - AWS (using IAM user access keys)
   - GitHub (personal access token)
   - SonarQube

## Step 9: Trigger First Pipeline

### GitHub Actions
```bash
# Just push to main or develop branch
git push origin main

# Monitor in Actions tab
```

### Jenkins
1. Open Jenkins at http://localhost:8080
2. Create new Pipeline job
3. Point to repository and select Jenkinsfile
4. Click "Build Now"

## Troubleshooting

### Docker Issues
```bash
# Check Docker daemon
docker ps

# Verify Docker Compose
docker-compose --version

# Clear Docker cache
docker system prune -a
```

### Database Connection
```bash
# Test PostgreSQL connection
docker exec postgres psql -U postgres -c "SELECT 1"
```

### Permission Issues
```bash
# Fix script permissions
chmod +x jenkins/scripts/*.sh

# Fix Docker socket permissions (Linux)
sudo usermod -aG docker $USER
```

## Next Steps

1. Configure SonarQube quality gates
2. Set up health check endpoints in your application
3. Configure Slack notifications
4. Set up monitoring with CloudWatch
5. Create deployment pipelines for staging/production
6. Review security scanning results
7. Implement rollback procedures

## Support

For issues or questions:
1. Check the [TROUBLESHOOTING.md](TROUBLESHOOTING.md) guide
2. Review logs: `docker-compose logs -f`
3. Open an issue on GitHub
