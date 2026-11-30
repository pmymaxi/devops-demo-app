#!/usr/bin/env bash

set -euo pipefail

BASE_URL="${BASE_URL:-http://127.0.0.1:18080}"
EXPECTED_VERSION="${EXPECTED_VERSION:-0.1.0}"
EXPECTED_BUILD="${EXPECTED_BUILD:-local}"

echo "Проверка приложения: $BASE_URL"

command -v curl >/dev/null || {
    echo "ОШИБКА: для проверки необходим curl"
    exit 1
}

RESPONSE=$(curl --fail --silent --show-error \
    --max-time 10 "$BASE_URL/")

grep -Fq '<title>DevOps Diploma — Demo Application</title>' \
    <<< "$RESPONSE" || {
    echo "ОШИБКА: заголовок HTML-страницы не найден"
    exit 1
}

grep -Fq "Версия приложения" <<< "$RESPONSE"
grep -Fq "$EXPECTED_VERSION" <<< "$RESPONSE"
grep -Fq "$EXPECTED_BUILD" <<< "$RESPONSE"

echo "УСПЕХ: HTTP-проверка приложения пройдена"
echo "Версия: $EXPECTED_VERSION"
echo "Сборка: $EXPECTED_BUILD"
