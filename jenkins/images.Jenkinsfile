def services = [
    [name: 'frontend', path: 'app/frontend'],
    [name: 'backend',  path: 'app/backend'],
    [name: 'mailer',   path: 'app/mailer'],
]

def toBuild = []

pipeline {
    agent any

    triggers {
        pollSCM('H/5 * * * *')
    }

    options {
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '50'))
        timeout(time: 45, unit: 'MINUTES')
        timestamps()
        ansiColor('xterm')
    }

    parameters {
        gitParameter(name: 'APP_BRANCH', description: 'Branch of masons-app. Only main is pushed to ECR, other branches are built and scanned',
                     type: 'PT_BRANCH', defaultValue: 'main', branchFilter: 'origin/(.*)',
                     useRepository: '.*masons-app.*', sortMode: 'ASCENDING_SMART',
                     selectedValue: 'DEFAULT', quickFilterEnabled: true)

        booleanParam(name: 'ALLOW_VULNERABLE', defaultValue: false,
                     description: 'Push even if Trivy finds problems. Only for dev. The build turns yellow')
    }

    environment {
        APP_REPO = 'https://github.com/district-53/masons-app.git'
        REGISTRY = '997969683865.dkr.ecr.eu-north-1.amazonaws.com'
        SONAR_URL = 'http://localhost:9000'
        SONAR_SCANNER = 'sonarsource/sonar-scanner-cli:12.5.0.4351_8.5.0'
    }

    stages {
        stage('Checkout') {
            steps {
                dir('masons-app') {
                    git url: env.APP_REPO, branch: 'main'
                    sh 'git checkout -q "origin/$APP_BRANCH"'
                    sh 'git log -1 --format="Commit %h by %an: %s"'
                }
            }
        }

        stage('Find changes') {
            steps {
                dir('masons-app') {
                    script {
                        for (s in services) {
                            if (!fileExists("${s.path}/Dockerfile")) {
                                echo "${s.name}: no Dockerfile, skipped"
                                continue
                            }
                            def tag = sh(script: "git log -1 --format=%h --abbrev=12 -- ${s.path}", returnStdout: true).trim()
                            def found = sh(
                                script: "aws ecr batch-get-image --repository-name masons/${s.name} --image-ids imageTag=${tag} --query 'length(images)' --output text",
                                returnStdout: true
                            ).trim()
                            if (found == '0') {
                                echo "${s.name}: ${tag}, will be built"
                                toBuild.add([name: s.name, path: s.path, tag: tag])
                            } else {
                                echo "${s.name}: ${tag} is already in ECR, skipped"
                            }
                        }
                        def names = toBuild.collect { it.name }.join(', ') ?: 'nothing new'
                        currentBuild.displayName = "#${env.BUILD_NUMBER} · ${params.APP_BRANCH} · ${names}"
                    }
                }
            }
        }
        
        stage('Tests') {
            steps {
                dir('masons-app') {
                    sh(label: 'Backend', script: '''
                        docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -e DJANGO_SECRET_KEY=only-for-tests -e DATABASE_URL=sqlite:////tmp/test.sqlite3 \\
                            -v "$PWD:/usr/src" -w /usr/src/app/backend python:3.13-slim-trixie \\
                            sh -c 'pip install -q --user -r requirements.txt coverage==7.18.1 && python -m coverage run --source=. manage.py test && python -m coverage xml'
                    ''')
                    sh(label: 'Frontend', script: '''
                        docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp \\
                            -v "$PWD:/usr/src" -w /usr/src/app/frontend node:24-alpine \\
                            sh -c 'npm ci --no-audit --no-fund && npm test -- --coverage'
                    ''')
                    sh(label: 'Mailer', script: '''
                        docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp \\
                            -v "$PWD:/usr/src" -w /usr/src/app/mailer golang:1.27-alpine \\
                            sh -c 'go test -coverprofile=coverage.out ./...'
                    ''')
                }
            }
        }

        stage('SonarQube') {
            environment {
                SONAR_PROJECT = "${params.APP_BRANCH == 'main' ? 'masons-app' : 'masons-app-branches'}"
            }
            steps {
                dir('masons-app') {
                    withCredentials([string(credentialsId: 'sonar-token', variable: 'SONAR_TOKEN')]) {
                        sh '''
                            docker run --rm --network host --user "$(id -u):$(id -g)" \\
                                -e SONAR_TOKEN -e SONAR_HOST_URL="$SONAR_URL" \\
                                -e SONAR_USER_HOME=/tmp/sonar -e SCANNER_WORKDIR_PATH=/tmp/sonar/work \\
                                -v "$PWD:/usr/src" "$SONAR_SCANNER" \\
                                -Dsonar.projectKey="$SONAR_PROJECT" -Dsonar.projectName="$SONAR_PROJECT"
                        '''
                    }
                }
            }
        }

        stage('ECR login') {
            when { expression { params.APP_BRANCH == 'main' && !toBuild.isEmpty() } }
            steps {
                sh 'aws ecr get-login-password | docker login --username AWS --password-stdin "$REGISTRY"'
            }
        }

        stage('Images') {
            when { expression { !toBuild.isEmpty() } }
            steps {
                dir('masons-app') {
                    script {
                        for (s in toBuild) {
                            catchError(buildResult: 'FAILURE', stageResult: 'FAILURE') {
                                withEnv(["IMAGE=${env.REGISTRY}/masons/${s.name}", "TAG=${s.tag}", "SRC=${s.path}"]) {
                                    stage("${s.name}: build") {
                                        sh 'docker build --pull --label "org.opencontainers.image.revision=$TAG" -t "$IMAGE:$TAG" "$SRC"'
                                    }
                                    stage("${s.name}: scan") {
                                        def scan = 'trivy image --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 --no-progress --table-mode detailed "$IMAGE:$TAG"'
                                        if (params.ALLOW_VULNERABLE) {
                                            catchError(buildResult: 'UNSTABLE', stageResult: 'UNSTABLE') {
                                                sh scan
                                            }
                                        } else {
                                            sh scan
                                        }
                                    }
                                    stage("${s.name}: push") {
                                        if (params.APP_BRANCH != 'main') {
                                            echo 'Not main, so not pushed'
                                            return
                                        }
                                        sh 'docker tag "$IMAGE:$TAG" "$IMAGE:main"'
                                        sh 'docker push "$IMAGE:main"'
                                        sh 'docker push "$IMAGE:$TAG"'
                                        s.pushed = true
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    post {
        always {
            script {
                def pushed = toBuild.findAll { it.pushed }.collect { "${it.name}:${it.tag}" }
                currentBuild.description = pushed ? "Pushed ${pushed.join(', ')}" : 'Nothing pushed'
            }
        }
        cleanup {
            sh 'docker logout "$REGISTRY" || true'
            sh 'docker image prune -af --filter "until=72h" || true'
            cleanWs()
        }
    }
}
