#!/bin/sh
set -e

# Cache config/routes/events/views once the real .env values are present.
# Skipped for quick test runs (e.g. "php -v") that have no APP_KEY.
if [ -n "$APP_KEY" ]; then
  php artisan optimize || echo "WARNING: php artisan optimize failed, continuing without cache"
fi

exec docker-php-entrypoint "$@"
