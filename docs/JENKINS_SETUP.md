# Jenkins Setup Guide

Complete guide for setting up Jenkins for the CI/CD pipeline.

## Prerequisites

- Jenkins 2.387+ (LTS version recommended)
- Docker and Docker Compose installed
- Git installed on Jenkins server
- GitHub account with personal access token

## Step 1: Start Jenkins

### Using Docker Compose

```bash
docker-compose -f docker/docker-compose.yml up jenkins
```

Access Jenkins at: http://localhost:8080

### Manual Installation

Download and install Jenkins from: https://www.jenkins.io/download/

## Step 2: Initial Jenkins Setup

1. Unlock Jenkins
   - Run: `docker logs jenkins` to get initial admin password
   - Enter password on setup page

2. Install Suggested Plugins
   - Pipeline
   - GitHub Integration
   - Docker Pipeline
   - SonarQube Scanner
   - CloudBees AWS Credentials
   - Slack Notification

3. Create Admin User
   - Set username and password
   - Save and continue

## Step 3: Install Additional Plugins

Go to **Manage Jenkins > Manage Plugins > Available**

Search and install:
- **Pipeline**: Pipeline
- **Pipeline: GitHub**: For GitHub integration
- **Pipeline: AWS Steps**: For AWS operations
- **SonarQube Scanner**: For code quality analysis
- **Slack Notification**: For Slack integration
- **Docker Pipeline**: For Docker support
- **Blue Ocean**: For better UI (optional)
- **Credentials Binding**: For secure credentials

## Step 4: Configure Global Settings

### SonarQube Configuration

1. Go to **Manage Jenkins > Configure System**
2. Find **SonarQube servers**
3. Add SonarQube server:
   - Name: `SonarQube`
   - Server URL: `http://sonarqube:9000` (for Docker) or your SonarQube URL
   - Server authentication token: Create token and add as Jenkins secret

### GitHub Configuration

1. Go to **Manage Jenkins > Configure System**
2. Find **GitHub**
3. Configure GitHub server:
   - API URL: `https://api.github.com`
   - Credentials: Add GitHub personal access token

### AWS Configuration

1. Go to **Manage Jenkins > Configure System**
2. Find **CloudBees AWS Credentials**
3. Add AWS credentials:
   - Access Key ID
   - Secret Access Key

### Slack Configuration

1. Go to **Manage Jenkins > Configure System**
2. Find **Slack**
3. Configure:
   - Workspace: Your Slack workspace
   - Integration Token: From Slack app
   - Channel: Default channel

## Step 5: Add Credentials

Go to **Manage Jenkins > Manage Credentials > System > Global credentials**

Add the following credentials:

### Docker Registry
```
Type: Username with password
Username: docker_username
Password: docker_password
ID: docker-registry
```

### GitHub Token
```
Type: Secret text
Secret: your_github_personal_token
ID: github-token
```

### SonarQube Token
```
Type: Secret text
Secret: your_sonarqube_token
ID: sonar-token
```

### AWS Credentials
```
Type: AWS Credentials
Access Key ID: your_aws_access_key
Secret Access Key: your_aws_secret_key
ID: aws-credentials
```

## Step 6: Create Pipeline Job

1. Click **New Item**
2. Enter job name: `my-app-pipeline`
3. Select **Pipeline**
4. Click **OK**

### Configure Pipeline

1. Under **Pipeline** section:
   - Definition: `Pipeline script from SCM`
   - SCM: `Git`
   - Repository URL: `https://github.com/yourusername/cicd-pipeline-template.git`
   - Credentials: Select GitHub token
   - Branch Specifier: `*/main` and `*/develop`
   - Script Path: `Jenkinsfile`

2. Build Triggers:
   - Check **GitHub hook trigger for GITScm polling**

3. Advanced:
   - Lightweight checkout: Unchecked

4. Click **Save**

## Step 7: Configure GitHub Webhook

1. Go to GitHub repository **Settings > Webhooks > Add webhook**
2. Configure:
   - Payload URL: `http://your-jenkins-server:8080/github-webhook/`
   - Content type: `application/json`
   - Events: `Push events` and `Pull requests`
   - Active: Checked

3. Click **Add webhook**

## Step 8: Configure Pipeline Parameters

In Jenkins job configuration, add Build Parameters:

```groovy
choice(name: 'ENVIRONMENT', choices: ['dev', 'staging', 'production'])
string(name: 'IMAGE_TAG', defaultValue: 'latest')
booleanParam(name: 'FORCE_DEPLOY', defaultValue: false)
```

## Step 9: Test Pipeline

1. Click **Build with Parameters** in Jenkins job
2. Select parameters
3. Click **Build**
4. Monitor progress in **Build Console Output**

## Step 10: Configure Notifications

### Email Notifications

1. Go to **Manage Jenkins > Configure System > Email Notification**
2. Configure SMTP server
3. In job configuration, add Post-build action: **Email Notification**

### Slack Notifications

1. Go to job configuration
2. Add Post-build action: **Slack Notifications**
3. Configure channel and message

## Pipeline Environment Variables

The Jenkinsfile uses these environment variables (configure in Jenkins):

```groovy
environment {
    DOCKER_REGISTRY = credentials('docker-registry-url')
    AWS_ACCOUNT_ID = credentials('aws-account-id')
    SONAR_HOST_URL = credentials('sonar-host-url')
    SONAR_LOGIN = credentials('sonar-token')
}
```

## Schedule Periodic Builds

To schedule nightly builds:

1. Go to job configuration
2. Under **Build Triggers**, click **Poll SCM**
3. Enter schedule: `H 2 * * *` (2 AM daily)

## Distributed Builds

To scale Jenkins with multiple agents:

1. Go to **Manage Jenkins > Manage Nodes and Clouds**
2. Add new node
3. Configure remote root directory and launch method
4. In job configuration, set **Restrict where this project can be run** to agent label

## Backup and Recovery

### Backup Jenkins

```bash
# Backup Jenkins home
docker exec jenkins tar czf /tmp/jenkins-backup.tar.gz /var/jenkins_home

# Copy backup locally
docker cp jenkins:/tmp/jenkins-backup.tar.gz ./jenkins-backup.tar.gz
```

### Restore Jenkins

```bash
# Copy backup to container
docker cp jenkins-backup.tar.gz jenkins:/tmp/

# Restore
docker exec jenkins bash -c "cd / && tar xzf /tmp/jenkins-backup.tar.gz"

# Restart Jenkins
docker restart jenkins
```

## Performance Tuning

### JVM Settings

Add to `JENKINS_JAVA_OPTS`:
```bash
-Xmx2048m -Xms512m -XX:+UseG1GC -XX:MaxGCPauseMillis=100
```

### Disable Unused Features

1. Go to **Manage Jenkins > Configure System**
2. Disable unused plugins that impact performance

### Clean Up Old Builds

1. In job configuration
2. Under **Build Discarder**, set:
   - Max # of builds to keep: 20
   - Max # of builds to keep with artifacts: 5

## Troubleshooting

### Pipeline Errors

Check console output:
```bash
docker logs jenkins | tail -100
```

### GitHub Webhook Issues

1. Verify webhook in GitHub settings
2. Check Jenkins logs for errors
3. Test webhook delivery in GitHub

### Docker Commands Failing

Ensure Docker socket is mounted in Jenkins container:
```yaml
volumes:
  - /var/run/docker.sock:/var/run/docker.sock
```

### Build Hanging

1. Check if agent is available
2. Verify timeouts in pipeline
3. Review system resources

## Integration with Other Tools

### SonarQube Quality Gates

```groovy
stage('Quality Gate') {
    steps {
        waitForQualityGate abortPipeline: true
    }
}
```

### Docker Registry Integration

```groovy
withRegistry('https://your-registry.azurecr.io', 'azureCredentials') {
    docker.image('myapp:latest').push()
}
```

## See Also

- [CI/CD Pipeline Template README](../README.md)
- [Setup Guide](SETUP.md)
- [AWS Deployment Guide](AWS_DEPLOYMENT.md)
- [Troubleshooting Guide](TROUBLESHOOTING.md)
