# Troubleshooting Guide

Common issues and solutions for the CI/CD pipeline.

## Table of Contents

1. [Docker Issues](#docker-issues)
2. [GitHub Actions Issues](#github-actions-issues)
3. [Jenkins Issues](#jenkins-issues)
4. [AWS Issues](#aws-issues)
5. [SonarQube Issues](#sonarqube-issues)
6. [Deployment Issues](#deployment-issues)
7. [Performance Issues](#performance-issues)

## Docker Issues

### Docker daemon not running

**Error**: `Cannot connect to Docker daemon`

**Solution**:
```bash
# Start Docker daemon
sudo systemctl start docker

# Verify Docker is running
docker ps

# Check Docker status
sudo systemctl status docker
```

### Permission denied while trying to connect to Docker socket

**Error**: `Got permission denied while trying to connect to the Docker daemon socket`

**Solution**:
```bash
# Add user to docker group
sudo usermod -aG docker $USER

# Apply group changes (logout/login or)
newgrp docker

# Verify
docker ps
```

### Docker Compose version issues

**Error**: `ERROR: docker-compose version is not compatible`

**Solution**:
```bash
# Update Docker Compose
sudo curl -L "https://github.com/docker/compose/releases/latest/download/docker-compose-$(uname -s)-$(uname -m)" \
  -o /usr/local/bin/docker-compose

sudo chmod +x /usr/local/bin/docker-compose

# Verify version
docker-compose --version
```

### Container fails to start

**Error**: Container exits immediately

**Solution**:
```bash
# Check container logs
docker logs container_name

# Inspect container
docker inspect container_name

# Check resource limits
docker stats

# Rebuild image
docker build --no-cache -f docker/Dockerfile -t my-app:latest .
```

### Out of disk space

**Error**: `no space left on device`

**Solution**:
```bash
# Clean up Docker resources
docker system prune -a

# Remove unused images
docker image prune -a

# Remove unused volumes
docker volume prune

# Check disk space
df -h
```

## GitHub Actions Issues

### Workflow not triggering

**Cause**: GitHub Actions not properly configured

**Solution**:
```bash
# 1. Verify workflow file syntax
# Check .github/workflows/ci-pipeline.yml is valid YAML

# 2. Check file path
ls -la .github/workflows/

# 3. Verify branch exists
git branch -a

# 4. Check repository settings
# Settings > Actions > Allow all actions and reusable workflows
```

### Authentication failures

**Error**: `Authentication failed for repository`

**Solution**:
```bash
# Verify GitHub token is set correctly
# Settings > Secrets > Check GITHUB_TOKEN

# For private repositories:
# - Generate personal access token on GitHub
# - Add token to repository secrets

# Verify token has correct scopes:
# - repo (full control)
# - workflow (GitHub Actions)
# - read:packages (if using packages)
```

### Workflow timeout

**Error**: `The operation timed out after 360 minutes`

**Solution**:
```yaml
# In workflow file, add timeout
jobs:
  build:
    runs-on: ubuntu-latest
    timeout-minutes: 60  # Set appropriate timeout
    steps:
      - uses: actions/checkout@v4
```

### Docker image push fails

**Error**: `Error response from daemon: login required`

**Solution**:
```bash
# Verify Docker credentials are set as secrets
# Settings > Secrets > Check DOCKER_REGISTRY_USERNAME and PASSWORD

# Test credentials locally
docker login ghcr.io -u username -p token

# In workflow, use login action
- uses: docker/login-action@v3
  with:
    registry: ghcr.io
    username: ${{ secrets.DOCKER_REGISTRY_USERNAME }}
    password: ${{ secrets.DOCKER_REGISTRY_PASSWORD }}
```

### SonarQube analysis fails

**Error**: `SonarQube analysis failed`

**Solution**:
```bash
# Verify SonarCloud token
# Settings > Secrets > Check SONAR_TOKEN

# Verify project key
# In workflow: -Dsonar.projectKey=correct-key

# Check token permissions
# SonarCloud > Account > Security > Generate new token

# Add organization if required
# In workflow: -Dsonar.organization=your-org
```

## Jenkins Issues

### Jenkins won't start

**Error**: Jenkins container fails to start

**Solution**:
```bash
# Check logs
docker logs jenkins

# Check Docker resources
docker stats

# Restart Jenkins
docker restart jenkins

# Check persistence
docker volume ls | grep jenkins
```

### Plugin installation fails

**Error**: `Failed to install plugin`

**Solution**:
```bash
# Wait for Jenkins to fully start
sleep 60

# Retry plugin installation
# Manage Jenkins > Manage Plugins > Available

# Or install via Jenkins groovy script
# Jenkins > Script Console > install plugins programmatically

# Clear Jenkins cache if needed
docker exec jenkins rm -rf /var/jenkins_home/plugins/*/.pinned
```

### Pipeline job not finding Jenkinsfile

**Error**: `No Jenkinsfile found`

**Solution**:
```bash
# Verify Jenkinsfile exists at root
git ls-files | grep Jenkinsfile

# Check Jenkins configuration
# Job > Configure > Pipeline > Script Path: Jenkinsfile

# Verify GitHub credentials in Jenkins
# Manage Jenkins > Manage Credentials

# Force repository rescan
# Job > Configure > Save > Build Now
```

### Groovy syntax errors in Jenkinsfile

**Error**: `org.codehaus.groovy.runtime.ProcessGroovyMethods`

**Solution**:
```groovy
# Use proper syntax for shell commands
sh '''
  echo "Hello World"
  bash script.sh
'''

# Not
sh 'echo "Hello World" && bash script.sh'

# Validate Jenkinsfile locally
# Use Jenkins Linter: https://jenkins.yourdomain.com/pipeline-model-converter/
```

### Build stuck or hanging

**Error**: Build never completes

**Solution**:
```bash
# Check if agent is available
# Manage Jenkins > Manage Nodes and Clouds

# Check for deadlocks in logs
docker logs jenkins | grep -i "deadlock\|stuck\|timeout"

# Kill stuck build
# Job > Build History > Build > Stop

# Increase timeout
timeout(time: 2, unit: 'HOURS') {
  // Pipeline stages
}
```

## AWS Issues

### Cannot authenticate to AWS

**Error**: `InvalidSignatureException` or `AccessDenied`

**Solution**:
```bash
# Verify AWS credentials
aws sts get-caller-identity

# Check IAM permissions
aws iam list-user-policies --user-name cicd-pipeline

# Verify environment variables
echo $AWS_ACCESS_KEY_ID
echo $AWS_SECRET_ACCESS_KEY
echo $AWS_REGION

# Update credentials
aws configure
```

### ECR image push fails

**Error**: `Error response from daemon: repository not found`

**Solution**:
```bash
# Create ECR repository if missing
aws ecr create-repository --repository-name my-app

# Get ECR login token
aws ecr get-login-password --region us-east-1 | \
  docker login --username AWS --password-stdin \
  123456789012.dkr.ecr.us-east-1.amazonaws.com

# Verify repository exists
aws ecr describe-repositories --repository-names my-app
```

### ECS service fails to deploy

**Error**: `ResourceNotFoundException` or `InvalidParameterException`

**Solution**:
```bash
# Verify cluster exists
aws ecs list-clusters

# Check ECS service
aws ecs describe-services --cluster production-cluster --services my-app-service

# Verify task definition
aws ecs describe-task-definition --task-definition my-app:1

# Check service logs
aws logs tail /ecs/my-app --follow

# Manually update service
aws ecs update-service \
  --cluster production-cluster \
  --service my-app-service \
  --task-definition my-app:latest \
  --force-new-deployment
```

### IAM role issues

**Error**: `User: arn:aws:iam::... is not authorized to perform...`

**Solution**:
```bash
# Check user policies
aws iam list-user-policies --user-name cicd-pipeline

# Check inline policies
aws iam get-user-policy --user-name cicd-pipeline --policy-name ECSCICDPolicy

# Verify role trust relationship
aws iam get-role --role-name ecsTaskExecutionRole

# Re-attach necessary policies
aws iam put-user-policy --user-name cicd-pipeline \
  --policy-name ECSCICDPolicy \
  --policy-document file://ecs-cicd-policy.json
```

### VPC/Networking issues

**Error**: `CannotPullContainerImage` or timeout connecting to services

**Solution**:
```bash
# Check security groups
aws ec2 describe-security-groups --group-ids sg-12345678

# Verify NAT gateway/internet gateway
aws ec2 describe-nat-gateways

# Check route tables
aws ec2 describe-route-tables

# Verify subnet routing
aws ec2 describe-subnets --subnet-ids subnet-12345678

# Test connectivity
aws ec2 describe-network-interfaces --filters "Name=vpc-id,Values=vpc-12345678"
```

## SonarQube Issues

### SonarQube container won't start

**Error**: `SonarQube startup failed`

**Solution**:
```bash
# Check logs
docker logs sonarqube

# Increase virtual memory (Linux)
sudo sysctl -w vm.max_map_count=262144

# Check database connection
docker exec sonarqube curl -u admin:admin http://localhost:9000/api/system/health

# Verify PostgreSQL is running
docker exec postgres pg_isready -U sonarqube
```

### Analysis results not appearing

**Error**: `SonarQube analysis completed but results missing`

**Solution**:
```bash
# Verify analysis completed
aws logs tail /ecs/my-app | grep "sonar"

# Check project in SonarQube
# SonarQube UI > Projects > My Project

# Verify token permissions
# SonarQube > Account > Security > Check token

# Run analysis locally
sonar-scanner \
  -Dsonar.projectKey=my-app \
  -Dsonar.sources=. \
  -Dsonar.host.url=http://localhost:9000 \
  -Dsonar.login=your_token
```

### Quality gate failing unexpectedly

**Error**: `Quality Gate Passed/Failed inconsistently`

**Solution**:
```bash
# Check quality gate settings
# SonarQube > Quality Gates > Edit

# Verify project association
# SonarQube > Projects > Select Project > Quality Gate

# Review gate conditions
# Ensure thresholds match your expectations

# Force analysis
# Delete previous analysis and re-run
```

## Deployment Issues

### Health check failing

**Error**: `Service failed health checks`

**Solution**:
```bash
# Verify application is running
docker exec my-app curl http://localhost:3000/health

# Check health check configuration
aws ecs describe-services --cluster production-cluster --services my-app-service

# Review application logs
docker logs my-app

# Test endpoint locally
curl -v http://localhost:3000/health

# Update health check path if needed
aws ecs update-service --cluster production-cluster \
  --services my-app-service \
  --health-check-grace-period-seconds 120
```

### Tasks not starting

**Error**: `Stopped running tasks`

**Solution**:
```bash
# Check stopped task reasons
aws ecs describe-tasks --cluster production-cluster --tasks task-arn

# Check CloudWatch logs
aws logs tail /ecs/my-app --follow

# Verify task definition
aws ecs describe-task-definition --task-definition my-app:1

# Check available resources
aws ecs describe-clusters --clusters production-cluster

# Scale up if needed
aws ecs update-service --cluster production-cluster \
  --service my-app-service \
  --desired-count 3
```

### Load balancer target unhealthy

**Error**: `Targets marked unhealthy`

**Solution**:
```bash
# Check target health
aws elbv2 describe-target-health --target-group-arn arn:aws:...

# Verify security group rules
aws ec2 describe-security-groups --group-ids sg-12345678

# Check application logs
docker logs my-app

# Test direct connection
docker exec my-app curl -v http://localhost:3000/health

# Update target group health check
aws elbv2 modify-target-group \
  --target-group-arn arn:aws:... \
  --health-check-interval-seconds 30
```

## Performance Issues

### Slow builds

**Solution**:
```bash
# Enable Docker layer caching
# In Dockerfile: order commands from least to most frequently changed

# Use .dockerignore to exclude unnecessary files
cat > .dockerignore << 'EOF'
node_modules
npm-debug.log
.git
.gitignore
README.md
.env
.DS_Store
EOF

# Parallel jobs in GitHub Actions
# Use: strategy.matrix for running jobs in parallel

# Increase build resources
# GitHub Actions: Consider switching to ubuntu-latest (more powerful)
# Jenkins: Use larger agents or distributed builds
```

### Slow deployments

**Solution**:
```bash
# Check ECS deployment
aws ecs describe-services --cluster production-cluster --services my-app-service

# Increase minimum healthy percent
aws ecs update-service --cluster production-cluster \
  --service my-app-service \
  --deployment-configuration "maximumPercent=200,minimumHealthyPercent=100"

# Pre-warm instances
# Use EC2 Auto Scaling or Fargate Spot

# Optimize container size
# Use multi-stage builds in Dockerfile
# Remove unnecessary dependencies
```

### High resource usage

**Solution**:
```bash
# Monitor container metrics
docker stats

# Reduce memory allocation
aws ecs update-service --cluster production-cluster \
  --services my-app-service \
  --task-definition my-app-task:2

# Enable resource limits
# Update ECS task definition with appropriate memory/CPU

# Check for memory leaks
# Review application logs and profiling data
```

## Still Having Issues?

1. Check logs in multiple places:
   - CloudWatch Logs
   - Docker container logs
   - Jenkins/GitHub Actions logs
   - Application logs

2. Enable debug logging:
   - Jenkins: Manage Jenkins > Script Console
   - Docker: Add `--debug` flag
   - AWS CLI: Add `--debug` flag

3. Reach out:
   - GitHub Issues
   - Stack Overflow (with `ci/cd` and `docker` tags)
   - AWS Support (for AWS-specific issues)

## See Also

- [Setup Guide](SETUP.md)
- [GitHub Actions Setup](GITHUB_ACTIONS_SETUP.md)
- [Jenkins Setup](JENKINS_SETUP.md)
- [AWS Deployment Guide](AWS_DEPLOYMENT.md)
