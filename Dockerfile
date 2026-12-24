# --- 1. PHP dependencies and composer install ---
FROM composer:2 AS vendor
WORKDIR /app
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-scripts --no-autoloader --prefer-dist --ignore-platform-req=ext-*
COPY . .
RUN composer dump-autoload --optimize --no-dev

# --- 2. Front-end assets (Vite) ---
FROM node:22-alpine AS assets
WORKDIR /app
COPY package*.json ./
RUN npm ci
COPY . .
COPY --from=vendor /app/vendor ./vendor
RUN npm run build

# --- 3. Runtime ---
FROM php:8.5-fpm AS app
ENV APP_DIR=/var/www/html/lbpayweb
RUN apt-get update && apt-get install -y --no-install-recommends \
      libzip-dev libicu-dev libpng-dev libjpeg62-turbo-dev libfreetype6-dev unzip libfcgi-bin curl libonig-dev libxml2-dev git gnupg \
 && docker-php-ext-configure gd --with-freetype --with-jpeg \
 && docker-php-ext-install -j"$(nproc)" pdo_mysql mbstring bcmath intl zip gd pcntl exif \
 && pecl install redis && docker-php-ext-enable redis \
 && rm -rf /var/lib/apt/lists/*
COPY docker/php/production.ini /usr/local/etc/php/conf.d/zz-production.ini
COPY docker/php/www.conf /usr/local/etc/php-fpm.d/zz-www.conf
WORKDIR ${APP_DIR}
COPY --chown=www-data:www-data . .
COPY --chown=www-data:www-data --from=vendor /app/vendor ./vendor
COPY --chown=www-data:www-data --from=assets /app/public/build ./public/build
# We make the web server (www-data) the owner of everything
# RUN chown -R www-data:www-data /var/www/html/lbpayweb
# RUN chown -R $USER:www-data /var/www/html/lbpayweb/storage /var/www/html/lbpayweb/bootstrap/cache
# RUN chmod -R 775 /var/www/html/lbpayweb/storage /var/www/html/lbpayweb/bootstrap/cache
RUN rm -f .env && mkdir -p storage/framework/{cache,sessions,views} storage/logs bootstrap/cache \
 && chown -R www-data:www-data storage bootstrap/cache
COPY docker/entrypoint.sh /usr/local/bin/lbpay-entrypoint
RUN chmod +x /usr/local/bin/lbpay-entrypoint
ARG APP_VERSION=dev
ENV APP_VERSION=${APP_VERSION}
ENTRYPOINT ["lbpay-entrypoint"]
CMD ["php-fpm"]

# --- 4. Nginx  (build with --target web) ---
FROM nginx:1.27-alpine AS web
COPY docker/nginx/default.conf /etc/nginx/conf.d/default.conf
COPY --from=app /var/www/html/lbpayweb/public /var/www/html/lbpayweb/public
