// Build, test, scan and release shipyard-service.
//
// Without the DEPLOY parameter the pipeline stops after the image scan: that part needs nothing
// but Docker and runs on every change. With DEPLOY it pushes the image and releases it to staging,
// waits for a person to approve, and releases the same image to production.

pipeline {
    agent any

    options {
        timestamps()
        timeout(time: 60, unit: 'MINUTES')
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '30'))
    }

    parameters {
        booleanParam(name: 'DEPLOY', defaultValue: false,
                description: 'Push the image and release it to Azure. Needs the azure-* credentials.')
    }

    environment {
        // set ACR_LOGIN_SERVER as a global Jenkins variable to use another registry
        REGISTRY = "${env.ACR_LOGIN_SERVER ?: 'shipyardregistry.azurecr.io'}"
        IMAGE_NAME = 'shipyard-service'
        TRIVY_IMAGE = 'aquasec/trivy:0.70.0'
    }

    stages {
        stage('Prepare') {
            steps {
                script {
                    env.GIT_SHORT = sh(script: 'git rev-parse --short=7 HEAD', returnStdout: true).trim()
                    env.APP_VERSION = sh(
                            script: 'cd app && mvn -B -q help:evaluate -Dexpression=project.version -DforceStdout',
                            returnStdout: true).trim()
                    env.IMAGE = "${env.REGISTRY}/${env.IMAGE_NAME}:${env.APP_VERSION}-${env.GIT_SHORT}-${env.BUILD_NUMBER}"
                    currentBuild.description = "${env.APP_VERSION} (${env.GIT_SHORT})"
                }
                echo "Building ${env.IMAGE}"
            }
        }

        stage('Build and test') {
            steps {
                dir('app') {
                    sh 'mvn -B verify'
                }
            }
            post {
                always {
                    junit 'app/target/surefire-reports/*.xml'
                }
            }
        }

        stage('Check deploy scripts') {
            steps {
                sh 'shellcheck -x scripts/*.sh'
            }
        }

        stage('Build image') {
            steps {
                sh '''
                    docker build \
                      --build-arg GIT_COMMIT="$GIT_SHORT" \
                      --build-arg APP_VERSION="$APP_VERSION" \
                      --tag "$IMAGE" \
                      app
                '''
            }
        }

        stage('Scan image') {
            steps {
                // Report HIGH and CRITICAL findings, then fail only on CRITICAL ones that have a fix.
                sh '''
                    trivy() {
                      docker run --rm \
                        -v /var/run/docker.sock:/var/run/docker.sock \
                        -v shipyard-trivy-cache:/root/.cache \
                        "$TRIVY_IMAGE" image --no-progress --ignore-unfixed "$@" "$IMAGE"
                    }
                    trivy --severity HIGH,CRITICAL --exit-code 0
                    trivy --severity CRITICAL --exit-code 1 --skip-db-update
                '''
            }
        }

        stage('Push image') {
            when { expression { params.DEPLOY } }
            steps {
                withAzure {
                    sh '''
                        az acr login --name "${REGISTRY%%.*}"
                        docker push "$IMAGE"
                    '''
                }
            }
        }

        stage('Deploy to staging') {
            when { expression { params.DEPLOY } }
            environment {
                RESOURCE_GROUP = 'rg-shipyard-staging'
                APP_NAME = 'shipyard-staging'
            }
            steps {
                withAzure {
                    sh 'REVISION_SUFFIX="b$BUILD_NUMBER-$GIT_SHORT" EXPECTED_COMMIT="$GIT_SHORT" scripts/deploy.sh'
                }
            }
        }

        stage('Approve production') {
            when { expression { params.DEPLOY } }
            steps {
                timeout(time: 1, unit: 'DAYS') {
                    input message: "Release ${env.APP_VERSION} (${env.GIT_SHORT}) to production? It is live on staging now.",
                            ok: 'Release'
                }
            }
        }

        stage('Deploy to production') {
            when { expression { params.DEPLOY } }
            environment {
                RESOURCE_GROUP = 'rg-shipyard-production'
                APP_NAME = 'shipyard-production'
            }
            steps {
                // deploy.sh moves traffic back by itself if the release fails after the switch
                withAzure {
                    sh 'REVISION_SUFFIX="b$BUILD_NUMBER-$GIT_SHORT" EXPECTED_COMMIT="$GIT_SHORT" scripts/deploy.sh'
                }
            }
        }
    }

    post {
        always {
            // images pile up on the build machine otherwise
            sh 'docker image rm "$IMAGE" || true'
        }
    }
}

/**
 * Signs in to Azure as the pipeline's service principal for the duration of the body.
 * The CLI keeps its login in the workspace, so builds never share or leak a session.
 */
def withAzure(Closure body) {
    withEnv(["AZURE_CONFIG_DIR=${env.WORKSPACE}/.azure"]) {
        withCredentials([
                string(credentialsId: 'azure-client-id', variable: 'AZURE_CLIENT_ID'),
                string(credentialsId: 'azure-client-secret', variable: 'AZURE_CLIENT_SECRET'),
                string(credentialsId: 'azure-tenant-id', variable: 'AZURE_TENANT_ID'),
                string(credentialsId: 'azure-subscription-id', variable: 'AZURE_SUBSCRIPTION_ID')
        ]) {
            sh '''
                az login --service-principal --username "$AZURE_CLIENT_ID" --password "$AZURE_CLIENT_SECRET" \
                  --tenant "$AZURE_TENANT_ID" --output none
                az account set --subscription "$AZURE_SUBSCRIPTION_ID"
            '''
            try {
                body()
            } finally {
                sh 'az logout || true; rm -rf "$AZURE_CONFIG_DIR"'
            }
        }
    }
}
