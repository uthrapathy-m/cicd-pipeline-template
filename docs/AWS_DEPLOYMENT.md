# AWS Deployment Guide

Complete guide for deploying the application to AWS ECS with CI/CD pipeline integration.

## Architecture Overview

```
GitHub/Jenkins
     ↓
Build & Push to ECR
     ↓
Update ECS Task Definition
     ↓
Deploy to ECS Service
     ↓
Health Check & Monitoring
```

## Prerequisites

- AWS Account with appropriate permissions
- AWS CLI v2 installed and configured
- VPC with at least 2 subnets in different AZs
- Security groups configured
- Load Balancer (ALB/NLB)
- CloudWatch Logs group

## Step 1: Set Up AWS IAM

### Create IAM User for CI/CD

```bash
# Create IAM user
aws iam create-user --user-name cicd-pipeline

# Create access keys
aws iam create-access-key --user-name cicd-pipeline

# Create policy for ECS, ECR, and CloudWatch
cat > ecs-cicd-policy.json << 'EOF'
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "ecr:GetAuthorizationToken",
        "ecr:BatchCheckLayerAvailability",
        "ecr:GetDownloadUrlForLayer",
        "ecr:BatchGetImage",
        "ecr:PutImage",
        "ecr:InitiateLayerUpload",
        "ecr:UploadLayerPart",
        "ecr:CompleteLayerUpload"
      ],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "ecs:UpdateService",
        "ecs:DescribeServices",
        "ecs:DescribeTaskDefinition",
        "ecs:DescribeTasks",
        "ecs:ListTasks",
        "ecs:RegisterTaskDefinition"
      ],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "logs:CreateLogGroup",
        "logs:CreateLogStream",
        "logs:PutLogEvents"
      ],
      "Resource": "arn:aws:logs:*:*:*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "iam:PassRole"
      ],
      "Resource": [
        "arn:aws:iam::*:role/ecsTaskExecutionRole",
        "arn:aws:iam::*:role/ecsTaskRole"
      ]
    }
  ]
}
EOF

# Attach policy
aws iam put-user-policy --user-name cicd-pipeline --policy-name ECSCICDPolicy --policy-document file://ecs-cicd-policy.json
```

### Create IAM Roles for ECS

```bash
# Create task execution role
aws iam create-role \
  --role-name ecsTaskExecutionRole \
  --assume-role-policy-document '{
    "Version": "2012-10-17",
    "Statement": [
      {
        "Effect": "Allow",
        "Principal": {
          "Service": "ecs-tasks.amazonaws.com"
        },
        "Action": "sts:AssumeRole"
      }
    ]
  }'

# Attach execution policy
aws iam attach-role-policy \
  --role-name ecsTaskExecutionRole \
  --policy-arn arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy

# Create task role
aws iam create-role \
  --role-name ecsTaskRole \
  --assume-role-policy-document '{
    "Version": "2012-10-17",
    "Statement": [
      {
        "Effect": "Allow",
        "Principal": {
          "Service": "ecs-tasks.amazonaws.com"
        },
        "Action": "sts:AssumeRole"
      }
    ]
  }'
```

## Step 2: Create ECR Repository

```bash
# Create ECR repository
aws ecr create-repository \
  --repository-name my-app \
  --region us-east-1

# Enable image scanning
aws ecr put-image-scanning-configuration \
  --repository-name my-app \
  --image-scanning-configuration scanOnPush=true \
  --region us-east-1

# Get login token
aws ecr get-login-password --region us-east-1 | \
  docker login --username AWS --password-stdin \
  123456789012.dkr.ecr.us-east-1.amazonaws.com
```

## Step 3: Create VPC and Networking

### Create VPC (if not exists)

```bash
# Create VPC
VPC_ID=$(aws ec2 create-vpc --cidr-block 10.0.0.0/16 \
  --query 'Vpc.VpcId' --output text)

# Create subnets
SUBNET1=$(aws ec2 create-subnet \
  --vpc-id $VPC_ID \
  --cidr-block 10.0.1.0/24 \
  --availability-zone us-east-1a \
  --query 'Subnet.SubnetId' --output text)

SUBNET2=$(aws ec2 create-subnet \
  --vpc-id $VPC_ID \
  --cidr-block 10.0.2.0/24 \
  --availability-zone us-east-1b \
  --query 'Subnet.SubnetId' --output text)

# Create Internet Gateway
IGW=$(aws ec2 create-internet-gateway \
  --query 'InternetGateway.InternetGatewayId' --output text)

aws ec2 attach-internet-gateway --internet-gateway-id $IGW --vpc-id $VPC_ID

# Create route table
RT=$(aws ec2 create-route-table --vpc-id $VPC_ID \
  --query 'RouteTable.RouteTableId' --output text)

aws ec2 create-route --route-table-id $RT \
  --destination-cidr-block 0.0.0.0/0 \
  --gateway-id $IGW

# Associate subnets with route table
aws ec2 associate-route-table --subnet-id $SUBNET1 --route-table-id $RT
aws ec2 associate-route-table --subnet-id $SUBNET2 --route-table-id $RT
```

### Create Security Groups

```bash
# ALB Security Group
ALB_SG=$(aws ec2 create-security-group \
  --group-name alb-sg \
  --description "ALB Security Group" \
  --vpc-id $VPC_ID \
  --query 'GroupId' --output text)

# Allow HTTP and HTTPS
aws ec2 authorize-security-group-ingress \
  --group-id $ALB_SG \
  --protocol tcp --port 80 --cidr 0.0.0.0/0

aws ec2 authorize-security-group-ingress \
  --group-id $ALB_SG \
  --protocol tcp --port 443 --cidr 0.0.0.0/0

# ECS Security Group
ECS_SG=$(aws ec2 create-security-group \
  --group-name ecs-sg \
  --description "ECS Security Group" \
  --vpc-id $VPC_ID \
  --query 'GroupId' --output text)

# Allow traffic from ALB
aws ec2 authorize-security-group-ingress \
  --group-id $ECS_SG \
  --protocol tcp --port 3000 \
  --source-group $ALB_SG
```

## Step 4: Create ECS Cluster

```bash
# Create cluster
aws ecs create-cluster \
  --cluster-name production-cluster \
  --cluster-settings name=containerInsights,value=enabled

# Create CloudWatch log group
aws logs create-log-group --log-group-name /ecs/my-app

# Set retention
aws logs put-retention-policy \
  --log-group-name /ecs/my-app \
  --retention-in-days 30
```

## Step 5: Create Load Balancer

```bash
# Create Application Load Balancer
ALB=$(aws elbv2 create-load-balancer \
  --name my-app-alb \
  --subnets $SUBNET1 $SUBNET2 \
  --security-groups $ALB_SG \
  --scheme internet-facing \
  --type application \
  --query 'LoadBalancers[0].LoadBalancerArn' --output text)

# Create target group
TG=$(aws elbv2 create-target-group \
  --name my-app-tg \
  --protocol HTTP \
  --port 3000 \
  --vpc-id $VPC_ID \
  --health-check-enabled \
  --health-check-path /health \
  --health-check-interval-seconds 30 \
  --health-check-timeout-seconds 5 \
  --healthy-threshold-count 2 \
  --unhealthy-threshold-count 3 \
  --query 'TargetGroups[0].TargetGroupArn' --output text)

# Create listener
aws elbv2 create-listener \
  --load-balancer-arn $ALB \
  --protocol HTTP \
  --port 80 \
  --default-actions Type=forward,TargetGroupArn=$TG
```

## Step 6: Register Task Definition

```bash
# Update the task definition with your values
sed -i 's/123456789012/YOUR_AWS_ACCOUNT_ID/g' aws/ecs-task-definition.json

# Register task definition
TASK_DEF=$(aws ecs register-task-definition \
  --cli-input-json file://aws/ecs-task-definition.json \
  --query 'taskDefinition.taskDefinitionArn' --output text)

echo "Task Definition: $TASK_DEF"
```

## Step 7: Create ECS Service

```bash
# Update service definition
sed -i 's/subnet-12345678/'"$SUBNET1"'/g' aws/ecs-service.json
sed -i 's/sg-12345678/'"$ECS_SG"'/g' aws/ecs-service.json
sed -i 's|arn:aws:elasticloadbalancing.*|'"$TG"'|g' aws/ecs-service.json

# Create service
aws ecs create-service \
  --cluster production-cluster \
  --cli-input-json file://aws/ecs-service.json
```

## Step 8: Configure Auto Scaling

```bash
# Register scalable target
aws application-autoscaling register-scalable-target \
  --service-namespace ecs \
  --resource-id service/production-cluster/my-app-service \
  --scalable-dimension ecs:service:DesiredCount \
  --min-capacity 2 \
  --max-capacity 10

# Create CPU scaling policy
aws application-autoscaling put-scaling-policy \
  --policy-name cpu-scaling \
  --service-namespace ecs \
  --resource-id service/production-cluster/my-app-service \
  --scalable-dimension ecs:service:DesiredCount \
  --policy-type TargetTrackingScaling \
  --target-tracking-scaling-policy-configuration '{
    "TargetValue": 70.0,
    "PredefinedMetricSpecification": {
      "PredefinedMetricType": "ECSServiceAverageCPUUtilization"
    },
    "ScaleOutCooldown": 60,
    "ScaleInCooldown": 300
  }'
```

## Step 9: Configure Secrets Manager

```bash
# Create database URL secret
aws secretsmanager create-secret \
  --name prod/database-url \
  --secret-string "postgresql://user:password@host:5432/dbname"

# Create API key secret
aws secretsmanager create-secret \
  --name prod/api-key \
  --secret-string "your-api-key"
```

## Step 10: Set Up CloudWatch Monitoring

```bash
# Create CPU alarm
aws cloudwatch put-metric-alarm \
  --alarm-name my-app-high-cpu \
  --alarm-description "Alert when CPU is high" \
  --metric-name CPUUtilization \
  --namespace AWS/ECS \
  --statistic Average \
  --period 300 \
  --threshold 80 \
  --comparison-operator GreaterThanThreshold \
  --dimensions Name=ServiceName,Value=my-app-service Name=ClusterName,Value=production-cluster

# Create Memory alarm
aws cloudwatch put-metric-alarm \
  --alarm-name my-app-high-memory \
  --alarm-description "Alert when memory is high" \
  --metric-name MemoryUtilization \
  --namespace AWS/ECS \
  --statistic Average \
  --period 300 \
  --threshold 80 \
  --comparison-operator GreaterThanThreshold \
  --dimensions Name=ServiceName,Value=my-app-service Name=ClusterName,Value=production-cluster
```

## Step 11: Deploy Using CloudFormation (Alternative)

```bash
# Deploy entire infrastructure
aws cloudformation create-stack \
  --stack-name my-app-infrastructure \
  --template-body file://aws/cloudformation-template.yml \
  --parameters ParameterKey=EnvironmentName,ParameterValue=production \
  --capabilities CAPABILITY_NAMED_IAM \
  --region us-east-1

# Wait for completion
aws cloudformation wait stack-create-complete \
  --stack-name my-app-infrastructure \
  --region us-east-1

# Get outputs
aws cloudformation describe-stacks \
  --stack-name my-app-infrastructure \
  --query 'Stacks[0].Outputs' \
  --region us-east-1
```

## Step 12: Verify Deployment

```bash
# Check ECS service
aws ecs describe-services \
  --cluster production-cluster \
  --services my-app-service

# Check task status
aws ecs list-tasks \
  --cluster production-cluster \
  --service-name my-app-service

# Check ALB
aws elbv2 describe-load-balancers --names my-app-alb

# Check target health
aws elbv2 describe-target-health --target-group-arn $TG
```

## Blue-Green Deployment

For zero-downtime deployments:

1. Create new task definition with new image
2. Create second ECS service with new task definition
3. Route traffic to new service via ALB
4. Monitor metrics
5. Decommission old service

## Rollback Procedure

```bash
# Get previous task definition
PREV_TASK_DEF=$(aws ecs list-task-definitions \
  --family-prefix my-app \
  --sort DESC \
  --max-items 2 \
  --query 'taskDefinitionArns[1]' --output text)

# Update service with previous task definition
aws ecs update-service \
  --cluster production-cluster \
  --service my-app-service \
  --task-definition $PREV_TASK_DEF \
  --force-new-deployment
```

## Monitoring and Logging

### View Logs

```bash
# CloudWatch logs
aws logs tail /ecs/my-app --follow

# ECS task logs
aws ecs describe-tasks \
  --cluster production-cluster \
  --tasks task-arn \
  --query 'tasks[0].containers[0].logConfiguration'
```

### CloudWatch Metrics

View in AWS Console or via CLI:
```bash
aws cloudwatch get-metric-statistics \
  --namespace AWS/ECS \
  --metric-name CPUUtilization \
  --dimensions Name=ServiceName,Value=my-app-service Name=ClusterName,Value=production-cluster \
  --start-time 2023-01-01T00:00:00Z \
  --end-time 2023-01-02T00:00:00Z \
  --period 300 \
  --statistics Average,Maximum
```

## Cost Optimization

1. Use Fargate Spot for non-critical workloads
2. Set appropriate CPU/memory allocations
3. Configure auto-scaling properly
4. Use lifecycle policies for ECR images
5. Enable CloudWatch Container Insights

## Security Best Practices

1. Use IAM roles instead of access keys
2. Enable ECR image scanning
3. Use private subnets for ECS tasks
4. Enable VPC Flow Logs
5. Use Secrets Manager for sensitive data
6. Implement resource-based policies
7. Enable AWS CloudTrail for auditing

## See Also

- [CI/CD Pipeline Template README](../README.md)
- [Setup Guide](SETUP.md)
- [GitHub Actions Setup](GITHUB_ACTIONS_SETUP.md)
- [Jenkins Setup](JENKINS_SETUP.md)
- [Troubleshooting Guide](TROUBLESHOOTING.md)
