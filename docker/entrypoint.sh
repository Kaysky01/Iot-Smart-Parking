#!/bin/sh
# =============================================================================
# Smart Parking IoT — Container Entrypoint
# Runs once on container startup to prepare the Laravel application
# =============================================================================
set -e

echo "[entrypoint] Starting Smart Parking IoT container..."

# ---------- Wait for MySQL on the host to be reachable ----------------------
if [ -n "$DB_HOST" ]; then
    echo "[entrypoint] Waiting for MySQL at ${DB_HOST}:${DB_PORT:-3306}..."
    max_retries=30
    retry=0
    while ! php -r "
        try {
            new PDO(
                'mysql:host=${DB_HOST};port=${DB_PORT:-3306};dbname=${DB_DATABASE}',
                '${DB_USERNAME}',
                '${DB_PASSWORD}',
                [PDO::ATTR_TIMEOUT => 3]
            );
            echo 'connected';
            exit(0);
        } catch (PDOException \$e) {
            exit(1);
        }
    " 2>/dev/null; do
        retry=$((retry + 1))
        if [ $retry -ge $max_retries ]; then
            echo "[entrypoint] ERROR: Could not connect to MySQL after ${max_retries} attempts"
            exit 1
        fi
        echo "[entrypoint]   ... attempt ${retry}/${max_retries}, retrying in 2s"
        sleep 2
    done
    echo "[entrypoint] MySQL connection established."
fi

# ---------- Copy public assets to shared volume (for Nginx) ------------------
if [ -d "/var/www/html/public" ]; then
    echo "[entrypoint] Syncing public assets..."
fi

# ---------- Create storage link if not exists --------------------------------
if [ ! -L "/var/www/html/public/storage" ]; then
    php artisan storage:link --quiet 2>/dev/null || true
fi

# ---------- Laravel production caches (only for main app, not workers) -------
if [ "$1" = "php-fpm" ]; then
    echo "[entrypoint] Building Laravel caches..."
    php artisan config:cache
    php artisan route:cache
    php artisan view:cache
    php artisan event:cache
    echo "[entrypoint] Laravel caches built successfully."
fi

echo "[entrypoint] Container ready. Executing: $@"
exec "$@"
