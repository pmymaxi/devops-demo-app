# DevOps Diploma — Demo Application

Демонстрационное статическое веб-приложение на базе Nginx.

## Состав проекта

- `app/` — HTML-страница приложения.
- `Dockerfile` — сборка Docker-образа.
- `tests/smoke-test.sh` — проверка HTTP-ответа и информации о сборке.
- `k8s/` — манифесты Kubernetes.
- `Jenkinsfile` — Application CI/CD Pipeline.

## Сборка Docker-образа

При отправке изменений в ветку `main` Jenkins выполняет тестирование,
собирает Docker-образ и публикует его в Yandex Container Registry.

Образ получает тег `main-<короткий SHA коммита>`.

## Kubernetes-манифесты и первое развёртывание

- `k8s/namespace.yaml` и `k8s/service.yaml` применяются Ansible.
- `k8s/deployment.yaml.j2` — шаблон Deployment. Ansible подставляет Registry ID из Terraform Main и явно заданный тег опубликованного образа.
- Первоначальное развёртывание выполняется ролью `demo_app` из репозитория `devops-diploma-kubernetes` после настройки Jenkins WIF и YCR pull Secret.
- Для первого запуска используйте тег успешно опубликованного образа (`main-<12 символов SHA>` или `vMAJOR.MINOR.PATCH`).

После первоначального создания Deployment релизный pipeline обновляет образ существующего Deployment.

## Выпуск версии

Релиз создаётся Git-тегом в формате `vMAJOR.MINOR.PATCH`, например:

`v1.0.0`

При отправке тега Jenkins выполняет тестирование, собирает и публикует
версионный Docker-образ, а затем обновляет Deployment в Kubernetes.

## Параметры приложения

- Контейнер: Nginx.
- Порт: 80.
- Namespace Kubernetes: `devops-demo`.
- Deployment: `devops-demo`.
- Количество реплик: 2.

## Проверка

Тест `tests/smoke-test.sh` проверяет HTTP-ответ, заголовок HTML-страницы,
версию приложения и идентификатор коммита.
