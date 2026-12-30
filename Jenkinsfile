pipeline {
    agent any
    options {
        timeout(time: 15, unit: 'MINUTES')
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '10'))
    }
    triggers { pollSCM('H/5 * * * *') }
    stages {
        stage('Prepare Node.js') {
            steps {
                sh 'sh ci/setup-node.sh'
            }
        }
        stage('CI') {
            environment {
                PATH = "${env.WORKSPACE}/.ci-node/bin:${env.PATH}"
            }
            parallel {
                stage('Build client') {
                    steps {
                        dir('client') {
                            sh 'npm ci --no-audit --no-fund'
                            sh 'npm run build'
                            sh 'test -s dist/index.html'
                        }
                    }
                }
                stage('Test server') {
                    steps {
                        dir('server') {
                            sh 'npm ci --ignore-scripts --no-audit --no-fund'
                            sh 'node --test test/book.test.js'
                        }
                    }
                }
            }
        }
        stage('Archive') {
            steps {
                sh 'tar -czf curatenest-client.tar.gz -C client/dist .'
                archiveArtifacts artifacts: 'curatenest-client.tar.gz', fingerprint: true
            }
        }
    }
}
