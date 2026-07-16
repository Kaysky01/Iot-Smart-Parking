# =============================================================================
# Smart Parking IoT — Production Dockerfile
# Laravel 13 + PHP 8.4-FPM (Debian Bookworm)
# Multi-stage: build assets → production image
# =============================================================================

# ---------------------------------------------------------------------------
# Stage 1: Build frontend assets with Node.js
# ---------------------------------------------------------------------------
FROM node:22-alpine AS assets-builder

WORKDIR /build

# Copy package manifests first for Docker layer caching
COPY package.json package-lock.json ./

RUN npm ci --ignore-scripts

# Copy source files needed for Vite build
COPY vite.config.js ./
COPY resources/ resources/
# Tailwind may scan Blade templates for class names
COPY app/ app/

# Build production assets
RUN npm run build


# ---------------------------------------------------------------------------
# Stage 2: Install PHP dependencies with Composer
# ---------------------------------------------------------------------------
FROM composer:2 AS composer-builder

WORKDIR /build

# Copy composer manifests first for layer caching
COPY composer.json composer.lock ./

# Install dependencies without dev packages, no scripts (no artisan yet)
RUN composer install \
    --no-dev \
    --no-interaction \
    --no-scripts \
    --prefer-dist \
    --optimize-autoloader

# Copy full source so post-install scripts can run
COPY . .

# Run post-autoload-dump scripts (package:discover etc.)
RUN composer run-script post-autoload-dump


# ---------------------------------------------------------------------------
# Stage 3: Production image
# ---------------------------------------------------------------------------
FROM php:8.4-fpm-bookworm AS production

LABEL maintainer="Smart Parking IoT <admin@smartparking.biz.id>"
LABEL description="Laravel 13 PHP-FPM production image"

# Build arguments
ARG APP_ENV=production
ARG APP_USER=www-data

# Prevent interactive prompts
ENV DEBIAN_FRONTEND=noninteractive

# -- Install system dependencies & PHP extensions ----------------------------
RUN apt-get update && apt-get install -y --no-install-recommends \
        # Required for MySQL
        default-mysql-client \
        # Required for GD (image processing)
        libpng-dev \
        libjpeg62-turbo-dev \
        libfreetype6-dev \
        libwebp-dev \
        # Required for zip
        libzip-dev \
        unzip \
        # Required for intl
        libicu-dev \
        # Required for curl
        libcurl4-openssl-dev \
        # Required for xml
        libxml2-dev \
        # Useful utils
        curl \
        ca-certificates \
    && docker-php-ext-configure gd \
        --with-freetype \
        --with-jpeg \
        --with-webp \
    && docker-php-ext-install -j$(nproc) \
        pdo_mysql \
        mysqli \
        gd \
        zip \
        intl \
        opcache \
        pcntl \
        bcmath \
        sockets \
        exif \
    && pecl install redis \
    && docker-php-ext-enable redis \
    # Cleanup
    && apt-get purge -y --auto-remove -o APT::AutoRemove::RecommendsImportant=false \
    && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

# -- PHP configuration for production ----------------------------------------
COPY docker/php/php-production.ini /usr/local/etc/php/conf.d/99-production.ini
COPY docker/php/www.conf /usr/local/etc/php-fpm.d/zz-docker.conf

# -- Healthcheck script (COPY before source cleanup) -------------------------
COPY docker/php-fpm-healthcheck /usr/local/bin/php-fpm-healthcheck
RUN chmod +x /usr/local/bin/php-fpm-healthcheck

# -- Entrypoint script (COPY before source cleanup) --------------------------
COPY docker/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

# -- Set working directory ---------------------------------------------------
WORKDIR /var/www/html

# -- Copy application from build stages -------------------------------------
# Copy composer-installed vendor
COPY --from=composer-builder /build/vendor ./vendor

# Copy built frontend assets
COPY --from=assets-builder /build/public/build ./public/build

# Copy application source
COPY . .

# Remove files not needed in production
RUN rm -rf \
    node_modules \
    tests \
    .git \
    .github \
    .env \
    .env.example \
    .env.production \
    .editorconfig \
    .phpunit.result.cache \
    phpunit.xml \
    vite.config.js \
    package.json \
    package-lock.json \
    .npmrc \
    README.md \
    docker/ \
    deploy.sh \
    .dockerignore

# -- Create storage directory structure & set permissions --------------------
RUN mkdir -p \
        storage/app/public \
        storage/framework/cache/data \
        storage/framework/sessions \
        storage/framework/testing \
        storage/framework/views \
        storage/logs \
        bootstrap/cache \
    && chown -R ${APP_USER}:${APP_USER} /var/www/html \
    && chmod -R 775 storage bootstrap/cache \
    && chmod -R 755 public

# -- Switch to non-root user -------------------------------------------------
USER ${APP_USER}

# -- Expose PHP-FPM port -----------------------------------------------------
EXPOSE 9000

# -- Healthcheck (PHP-FPM ping) ----------------------------------------------
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD php-fpm-healthcheck || exit 1

ENTRYPOINT ["entrypoint.sh"]
CMD ["php-fpm"]
