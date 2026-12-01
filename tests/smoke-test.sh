#!/usr/bin/env bash

set -euo pipefail

BASE_URL="${BASE_URL:-http://127.0.0.1:18080}"
EXPECTED_VERSION="${EXPECTED_VERSION:-0.1.0}"
EXPECTED_BUILD="${EXPECTED_BUILD:-local}"

echo "Проверка приложения: $BASE_URL"

if ! command -v curl >/dev/null 2>&1; then
    echo "ОШИБКА: для проверки необходим curl"
    exit 1
fi

RESPONSE=$(curl --fail --silent --show-error \
    --max-time 10 "$BASE_URL/")

if ! grep -Fq '<title>DevOps Diploma — Demo Application</title>' <<< "$RESPONSE"; then
    echo "ОШИБКА: заголовок HTML-страницы не найден"
    exit 1
fi

if ! grep -Fq '<dt>APP VERSION</dt>' <<< "$RESPONSE"; then
    echo "ОШИБКА: поле APP VERSION не найдено"
    exit 1
fi

if ! grep -Fq '<dt>BUILD COMMIT</dt>' <<< "$RESPONSE"; then
    echo "ОШИБКА: поле BUILD COMMIT не найдено"
    exit 1
fi

if ! grep -Fq "$EXPECTED_VERSION" <<< "$RESPONSE"; then
    echo "ОШИБКА: ожидаемая версия $EXPECTED_VERSION не найдена"
    exit 1
fi

if ! grep -Fq "$EXPECTED_BUILD" <<< "$RESPONSE"; then
    echo "ОШИБКА: ожидаемый коммит $EXPECTED_BUILD не найден"
    exit 1
fi

echo "УСПЕХ: HTTP-проверка приложения пройдена"
echo "Версия: $EXPECTED_VERSION"
echo "Сборка: $EXPECTED_BUILD"