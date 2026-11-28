FROM nginx:stable-alpine

ARG APP_VERSION=dev
ARG BUILD_COMMIT=local

COPY app/ /usr/share/nginx/html/

RUN sed -i "s|__APP_VERSION__|${APP_VERSION}|g" \
        /usr/share/nginx/html/index.html \
    && sed -i "s|__BUILD_COMMIT__|${BUILD_COMMIT}|g" \
        /usr/share/nginx/html/index.html

EXPOSE 80
