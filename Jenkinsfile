pipeline {
    agent {
        kubernetes {
            cloud 'kubernetes'
            namespace 'jenkins'
            serviceAccount 'jenkins-infra'
            defaultContainer 'tools'
            yaml '''
apiVersion: v1
kind: Pod
spec:
  serviceAccountName: jenkins-infra
  automountServiceAccountToken: true
  volumes:
    - name: yandex-oidc-token
      projected:
        sources:
          - serviceAccountToken:
              path: token
              audience: ycaud
              expirationSeconds: 3600
    - name: docker-config
      emptyDir: {}
    - name: buildkit-state
      emptyDir: {}
  containers:
    - name: tools
      image: alpine:3.22
      command:
        - /bin/sh
        - -c
        - cat
      tty: true
      envFrom:
        - configMapRef:
            name: jenkins-wif-config
      volumeMounts:
        - name: yandex-oidc-token
          mountPath: /var/run/secrets/tokens
          readOnly: true
        - name: docker-config
          mountPath: /docker-config
    - name: builder
      image: moby/buildkit:v0.20.2-rootless
      command:
        - /bin/sh
        - -c
        - cat
      tty: true
      envFrom:
        - configMapRef:
            name: jenkins-wif-config
      env:
        - name: BUILDKITD_FLAGS
          value: --oci-worker-no-process-sandbox
        - name: DOCKER_CONFIG
          value: /home/user/.docker
      securityContext:
        runAsUser: 1000
        runAsGroup: 1000
        seccompProfile:
          type: Unconfined
        appArmorProfile:
          type: Unconfined
      volumeMounts:
        - name: docker-config
          mountPath: /home/user/.docker
        - name: buildkit-state
          mountPath: /home/user/.local/share/buildkit
'''
        }
    }

    options {
        disableConcurrentBuilds()
        timeout(time: 45, unit: 'MINUTES')
        skipDefaultCheckout(true)
    }

    stages {
        stage('Получение исходного кода') {
            steps {
                script {
                    def checkoutInfo = checkout scm
                    env.GIT_COMMIT = checkoutInfo.GIT_COMMIT ?: env.GIT_COMMIT

                    if (!env.GIT_COMMIT) {
                        error('Не удалось определить SHA коммита после получения исходного кода.')
                    }
                }
            }
        }

        stage('Подготовка инструментов и версии') {
            steps {
                sh '''
                    set -eu

                    apk add --no-cache \
                        bash \
                        ca-certificates \
                        coreutils \
                        curl \
                        git \
                        jq \
                        python3

                    KUBECTL_VERSION="v1.36.4"

                    case "$(uname -m)" in
                        x86_64) KUBECTL_ARCH="amd64" ;;
                        aarch64) KUBECTL_ARCH="arm64" ;;
                        *)
                            echo "Неподдерживаемая архитектура: $(uname -m)" >&2
                            exit 1
                            ;;
                    esac

                    curl -fsSL \
                        "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/${KUBECTL_ARCH}/kubectl" \
                        -o /usr/local/bin/kubectl

                    chmod 0755 /usr/local/bin/kubectl

                    kubectl version --client
                '''

                script {
                    def shortCommit = env.GIT_COMMIT.take(12)

                    if (env.TAG_NAME) {
                        if (!(env.TAG_NAME ==~ /^v[0-9]+\.[0-9]+\.[0-9]+$/)) {
                            env.SKIP_PIPELINE = 'true'
                            currentBuild.result = 'NOT_BUILT'
                            echo "Тег ${env.TAG_NAME} не соответствует формату vMAJOR.MINOR.PATCH."
                        } else {
                            env.APP_VERSION = env.TAG_NAME
                            env.IMAGE_TAG = env.TAG_NAME
                            env.SKIP_PIPELINE = 'false'
                        }
                    } else if (env.BRANCH_NAME == 'main') {
                        env.APP_VERSION = "dev-${shortCommit}"
                        env.IMAGE_TAG = "main-${shortCommit}"
                        env.SKIP_PIPELINE = 'false'
                    } else {
                        env.SKIP_PIPELINE = 'true'
                        currentBuild.result = 'NOT_BUILT'
                        echo "Для ветки ${env.BRANCH_NAME} публикация не предусмотрена."
                    }
                }
            }
        }

        stage('Тестирование приложения') {
            when {
                expression { env.SKIP_PIPELINE != 'true' }
            }
            steps {
                sh '''
                    set -Eeuo pipefail

                    TEST_DIR="$(mktemp -d)"

                    cp -R app/. "$TEST_DIR/"

                    sed -i "s|__APP_VERSION__|${APP_VERSION}|g" \
                        "$TEST_DIR/index.html"

                    sed -i "s|__BUILD_COMMIT__|${GIT_COMMIT}|g" \
                        "$TEST_DIR/index.html"

                    python3 -m http.server 18080 \
                        --bind 127.0.0.1 \
                        --directory "$TEST_DIR" \
                        >/tmp/demo-http.log 2>&1 &

                    SERVER_PID=$!

                    trap 'kill "$SERVER_PID" 2>/dev/null || true; rm -rf "$TEST_DIR"' EXIT

                    READY="false"

                    for attempt in $(seq 1 15); do
                        if curl -fsS http://127.0.0.1:18080/ >/dev/null; then
                            READY="true"
                            break
                        fi
                        sleep 1
                    done

                    if [ "$READY" != "true" ]; then
                        echo "ОШИБКА: тестовый HTTP-сервер не запустился." >&2
                        cat /tmp/demo-http.log
                        exit 1
                    fi

                    BASE_URL="http://127.0.0.1:18080" \
                    EXPECTED_VERSION="$APP_VERSION" \
                    EXPECTED_BUILD="$GIT_COMMIT" \
                        bash tests/smoke-test.sh
                '''
            }
        }

        stage('Аутентификация WIF для YCR') {
            when {
                expression { env.SKIP_PIPELINE != 'true' }
            }
            steps {
                sh '''
                    set +x
                    set -eu
                    umask 077

                    : "${YC_SERVICE_ACCOUNT_ID:?Не задан Service Account ID}"
                    : "${YC_REGISTRY_ID:?Не задан идентификатор Container Registry}"

                    TOKEN_FILE="/var/run/secrets/tokens/token"

                    if [ ! -r "$TOKEN_FILE" ]; then
                        echo "Не найден проецируемый OIDC-токен Kubernetes." >&2
                        exit 1
                    fi

                    JWT="$(cat "$TOKEN_FILE")"

                    TOKEN_RESPONSE="$(
                        curl -fsS --retry 2 \
                            -X POST "https://auth.yandex.cloud/oauth/token" \
                            -H "Content-Type: application/x-www-form-urlencoded" \
                            --data-urlencode "grant_type=urn:ietf:params:oauth:grant-type:token-exchange" \
                            --data-urlencode "requested_token_type=urn:ietf:params:oauth:token-type:access_token" \
                            --data-urlencode "audience=$YC_SERVICE_ACCOUNT_ID" \
                            --data-urlencode "subject_token=$JWT" \
                            --data-urlencode "subject_token_type=urn:ietf:params:oauth:token-type:id_token"
                    )"

                    IAM_TOKEN="$(printf '%s' "$TOKEN_RESPONSE" | jq -er '.access_token')"

                    AUTH="$(printf 'iam:%s' "$IAM_TOKEN" | base64 | tr -d '\\n')"

                    mkdir -p /docker-config

                    printf '{"auths":{"cr.yandex":{"auth":"%s"}}}\\n' "$AUTH" \
                        > /docker-config/config.json

                    chown 1000:1000 /docker-config/config.json
                    chmod 0600 /docker-config/config.json

                    unset JWT TOKEN_RESPONSE IAM_TOKEN AUTH

                    echo "Аутентификация для Yandex Container Registry подготовлена."
                '''
            }
        }

        stage('Сборка и публикация Docker-образа') {
            when {
                expression { env.SKIP_PIPELINE != 'true' }
            }
            steps {
                withEnv([
                    "APP_VERSION=${env.APP_VERSION}",
                    "IMAGE_TAG=${env.IMAGE_TAG}",
                    "BUILD_COMMIT=${env.GIT_COMMIT}"
                ]) {
                    container('builder') {
                        sh '''
                            set -eu

                            : "${YC_REGISTRY_ID:?Не задан идентификатор Container Registry}"

                            IMAGE="cr.yandex/${YC_REGISTRY_ID}/devops-demo:${IMAGE_TAG}"

                            buildctl-daemonless.sh build \
                                --frontend dockerfile.v0 \
                                --local context=. \
                                --local dockerfile=. \
                                --opt "build-arg:APP_VERSION=${APP_VERSION}" \
                                --opt "build-arg:BUILD_COMMIT=${BUILD_COMMIT}" \
                                --output "type=image,name=${IMAGE},push=true"

                            echo "Опубликован образ: ${IMAGE}"
                        '''
                    }
                }
            }
        }

        stage('Деплой релизной версии в Kubernetes') {
            when {
                allOf {
                    buildingTag()
                    expression { env.SKIP_PIPELINE != 'true' }
                }
            }
            steps {
                withEnv([
                    "IMAGE_TAG=${env.IMAGE_TAG}"
                ]) {
                    sh '''
                        set -eu

                        : "${YC_REGISTRY_ID:?Не задан идентификатор Container Registry}"

                        IMAGE="cr.yandex/${YC_REGISTRY_ID}/devops-demo:${IMAGE_TAG}"

                        kubectl -n devops-demo set image \
                            deployment/devops-demo \
                            nginx="$IMAGE"

                        kubectl -n devops-demo rollout status \
                            deployment/devops-demo \
                            --timeout=180s

                        echo "Развёрнута версия: ${IMAGE}"
                    '''
                }
            }
        }
    }
}
