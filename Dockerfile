FROM php:8.4-cli-alpine

WORKDIR /var/www/html

RUN apk add --no-cache git curl libzip-dev oniguruma-dev \
    && docker-php-ext-install pdo_mysql mbstring zip pcntl \
    && apk add --no-cache --virtual .build-deps $PHPIZE_DEPS \
    && pecl install redis \
    && docker-php-ext-enable redis \
    && apk del .build-deps

COPY --from=composer:2.8 /usr/bin/composer /usr/bin/composer
