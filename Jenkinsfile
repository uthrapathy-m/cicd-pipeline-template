// Jenkins Declarative Pipeline for CI/CD
pipeline {
    agent any

    options {
        buildDiscarder(logRotator(numToKeepStr: '10'))
        timeout(time: 1, unit: 'HOURS')
        timestamps()
        ansiColor('xterm')
    }

    parameters {
        choice(name: 'ENVIRONMENT', choices: ['dev', 'staging', 'production'], description: 'Deployment environment')
        string(name: 'IMAGE_TAG', defaultValue: 'latest', description: 'Docker image tag')
    }

    environment {
        // Application Settings
        APP_NAME = 'my-app'
        DOCKER_REGISTRY = credentials('docker-registry-url')

        // AWS Settings
        AWS_ACCOUNT_ID = credentials('aws-account-id')
        AWS_REGION = 'us-east-1'
        ECR_REGISTRY = "${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
        ECR_REPO = "${ECR_REGISTRY}/${APP_NAME}"

        // SonarQube Settings
        SONAR_HOST_URL = credentials('sonar-host-url')
        SONAR_PROJECT_KEY = "${APP_NAME}"
        SONAR_LOGIN = credentials('sonar-token')

        // Git Settings
        GIT_COMMIT_SHORT = sh(script: "git rev-parse --short HEAD", returnStdout: true).trim()
        BUILD_VERSION = "${BUILD_NUMBER}-${GIT_COMMIT_SHORT}"
        IMAGE_TAG_FULL = "${IMAGE_TAG}-${BUILD_VERSION}"
    }

    stages {
        stage('Checkout') {
            steps {
                script {
                    echo "Checking out source code..."
                    checkout scm
                    sh 'git log -1 --pretty=format:"%H %s %an"'
                }
            }
        }

        stage('Build') {
            steps {
                script {
                    echo "Building Docker image: ${IMAGE_TAG_FULL}"
                    sh '''
                        bash jenkins/scripts/build.sh \
                            --image-name ${APP_NAME} \
                            --image-tag ${IMAGE_TAG_FULL} \
                            --registry ${ECR_REGISTRY}
                    '''
                }
            }
        }

        stage('Unit Tests') {
            steps {
                script {
                    echo "Running unit tests..."
                    sh '''
                        bash jenkins/scripts/test.sh \
                            --test-type unit \
                            --coverage-report
                    '''
                }
            }
            post {
                always {
                    junit allowEmptyResults: true, testResults: '**/test-results/*.xml'
                    publishCoverage adapters: [coberturaAdapter('**/coverage.xml')], sourceFileResolver: sourceFiles('STORE_LAST_BUILD')
                }
            }
        }

        stage('Integration Tests') {
            steps {
                script {
                    echo "Running integration tests..."
                    sh '''
                        bash jenkins/scripts/test.sh \
                            --test-type integration \
                            --coverage-report
                    '''
                }
            }
            post {
                always {
                    junit allowEmptyResults: true, testResults: '**/test-results/*.xml'
                }
            }
        }

        stage('Code Quality Analysis') {
            steps {
                script {
                    echo "Running SonarQube analysis..."
                    withSonarQubeEnv('SonarQube') {
                        sh '''
                            sonar-scanner \
                                -Dsonar.projectKey=${SONAR_PROJECT_KEY} \
                                -Dsonar.sources=. \
                                -Dsonar.exclusions=**/node_modules/**,**/test/**,**/dist/** \
                                -Dsonar.coverage.exclusions=**/test/**,**/tests/** \
                                -Dsonar.javascript.lcov.reportPaths=coverage/lcov.info \
                                -Dsonar.host.url=${SONAR_HOST_URL} \
                                -Dsonar.login=${SONAR_LOGIN}
                        '''
                    }
                }
            }
        }

        stage('Quality Gate') {
            steps {
                script {
                    echo "Waiting for SonarQube quality gate..."
                    timeout(time: 5, unit: 'MINUTES') {
                        waitForQualityGate abortPipeline: true
                    }
                }
            }
        }

        stage('Security Scanning') {
            parallel {
                stage('Container Scan') {
                    steps {
                        script {
                            echo "Scanning Docker image with Trivy..."
                            sh '''
                                bash jenkins/scripts/security-scan.sh \
                                    --image ${ECR_REGISTRY}/${APP_NAME}:${IMAGE_TAG_FULL} \
                                    --scan-type container \
                                    --fail-high
                            '''
                        }
                    }
                }
                stage('Dependency Scan') {
                    steps {
                        script {
                            echo "Scanning dependencies for vulnerabilities..."
                            sh '''
                                bash jenkins/scripts/security-scan.sh \
                                    --scan-type dependency \
                                    --fail-critical
                            '''
                        }
                    }
                }
            }
        }

        stage('Push to Registry') {
            when {
                anyOf {
                    branch 'main'
                    branch 'develop'
                    expression { params.ENVIRONMENT != 'dev' }
                }
            }
            steps {
                script {
                    echo "Pushing image to ECR: ${ECR_REPO}:${IMAGE_TAG_FULL}"
                    sh '''
                        aws ecr get-login-password --region ${AWS_REGION} | \
                        docker login --username AWS --password-stdin ${ECR_REGISTRY}

                        docker push ${ECR_REPO}:${IMAGE_TAG_FULL}
                        docker tag ${ECR_REPO}:${IMAGE_TAG_FULL} ${ECR_REPO}:latest
                        docker push ${ECR_REPO}:latest
                    '''
                }
            }
        }

        stage('Deploy') {
            when {
                anyOf {
                    branch 'main'
                    expression { params.ENVIRONMENT != 'dev' }
                }
            }
            steps {
                script {
                    echo "Deploying to ${ENVIRONMENT} environment..."
                    sh '''
                        bash jenkins/scripts/deploy.sh \
                            --environment ${ENVIRONMENT} \
                            --image-tag ${IMAGE_TAG_FULL} \
                            --app-name ${APP_NAME}
                    '''
                }
            }
        }

        stage('Health Check') {
            when {
                anyOf {
                    branch 'main'
                    expression { params.ENVIRONMENT != 'dev' }
                }
            }
            steps {
                script {
                    echo "Verifying deployment health..."
                    sh '''
                        bash jenkins/scripts/health-check.sh \
                            --environment ${ENVIRONMENT} \
                            --app-name ${APP_NAME} \
                            --max-retries 30 \
                            --retry-interval 10
                    '''
                }
            }
        }
    }

    post {
        always {
            script {
                echo "Cleaning up Docker resources..."
                sh '''
                    docker logout ${ECR_REGISTRY} || true
                    docker image prune -f --filter "until=72h" || true
                '''

                // Archive logs
                archiveArtifacts artifacts: '**/logs/**', allowEmptyArchive: true
            }
        }
        success {
            script {
                echo "Pipeline succeeded!"
                // Send success notification
                sh '''
                    if [ -z "${SLACK_WEBHOOK}" ]; then
                        echo "Slack webhook not configured"
                    else
                        curl -X POST ${SLACK_WEBHOOK} \
                            -H 'Content-Type: application/json' \
                            -d '{"text":"✅ Build ${BUILD_NUMBER} succeeded"}'
                    fi
                '''
            }
        }
        failure {
            script {
                echo "Pipeline failed!"
                // Send failure notification
                sh '''
                    if [ -z "${SLACK_WEBHOOK}" ]; then
                        echo "Slack webhook not configured"
                    else
                        curl -X POST ${SLACK_WEBHOOK} \
                            -H 'Content-Type: application/json' \
                            -d '{"text":"❌ Build ${BUILD_NUMBER} failed"}'
                    fi
                '''
            }
        }
    }
}
