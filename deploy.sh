#!/bin/bash
# =============================================================================
# Smart Parking IoT — Production Deployment Script
# =============================================================================
# Usage:
#   First time:  ./deploy.sh setup
#   Deploy:      ./deploy.sh deploy
#   Update:      ./deploy.sh update
#   Rollback:    ./deploy.sh rollback
#   Status:      ./deploy.sh status
#   Logs:        ./deploy.sh logs [service]
#   Shell:       ./deploy.sh shell
#   Migrate:     ./deploy.sh migrate
#   Restart:     ./deploy.sh restart
# =============================================================================

set -euo pipefail

# ---------- Configuration ----------
PROJECT_DIR="/opt/smartparking"
COMPOSE_FILE="${PROJECT_DIR}/docker-compose.yml"
ENV_FILE="${PROJECT_DIR}/.env.production"
BACKUP_DIR="${PROJECT_DIR}/backups"
GIT_REPO="https://github.com/YOUR_USERNAME/ParkingSistem.git"
GIT_BRANCH="main"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info()  { echo -e "${BLUE}[INFO]${NC}  $1"; }
log_ok()    { echo -e "${GREEN}[OK]${NC}    $1"; }
log_warn()  { echo -e "${YELLOW}[WARN]${NC}  $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# ---------- Prerequisite Checks ----------
check_prerequisites() {
    log_info "Checking prerequisites..."

    for cmd in docker git; do
        if ! command -v $cmd &> /dev/null; then
            log_error "$cmd is not installed"
            exit 1
        fi
    done

    # Check Docker Compose (v2 plugin)
    if ! docker compose version &> /dev/null; then
        log_error "Docker Compose v2 is not installed"
        exit 1
    fi

    log_ok "All prerequisites met"
}

# ---------- Initial Setup ----------
cmd_setup() {
    log_info "=== Initial Setup ==="
    check_prerequisites

    # Create directory structure
    log_info "Creating directory structure..."
    sudo mkdir -p "${PROJECT_DIR}"
    sudo mkdir -p "${PROJECT_DIR}/storage/app/public"
    sudo mkdir -p "${PROJECT_DIR}/storage/framework/cache/data"
    sudo mkdir -p "${PROJECT_DIR}/storage/framework/sessions"
    sudo mkdir -p "${PROJECT_DIR}/storage/framework/testing"
    sudo mkdir -p "${PROJECT_DIR}/storage/framework/views"
    sudo mkdir -p "${PROJECT_DIR}/storage/logs"
    sudo mkdir -p "${PROJECT_DIR}/bootstrap-cache"
    sudo mkdir -p "${PROJECT_DIR}/public"
    sudo mkdir -p "${BACKUP_DIR}"

    # Set permissions
    log_info "Setting directory permissions..."
    sudo chown -R www-data:www-data "${PROJECT_DIR}/storage"
    sudo chown -R www-data:www-data "${PROJECT_DIR}/bootstrap-cache"
    sudo chown -R www-data:www-data "${PROJECT_DIR}/public"
    sudo chmod -R 775 "${PROJECT_DIR}/storage"
    sudo chmod -R 775 "${PROJECT_DIR}/bootstrap-cache"
    sudo chmod -R 755 "${PROJECT_DIR}/public"

    # Clone repository (if not exists)
    if [ ! -d "${PROJECT_DIR}/src" ]; then
        log_info "Cloning repository..."
        sudo git clone -b "${GIT_BRANCH}" "${GIT_REPO}" "${PROJECT_DIR}/src"
    fi

    # Copy env file template
    if [ ! -f "${ENV_FILE}" ]; then
        log_info "Creating .env.production from template..."
        sudo cp "${PROJECT_DIR}/src/.env.production" "${ENV_FILE}"
        log_warn "IMPORTANT: Edit ${ENV_FILE} with your production values!"
        log_warn "  - Set APP_KEY (run: php artisan key:generate --show)"
        log_warn "  - Set DB_PASSWORD"
        log_warn "  - Update REVERB keys if needed"
    fi

    # Configure MySQL to accept connections from Docker
    log_info "Checking MySQL configuration..."
    if command -v mysql &> /dev/null; then
        log_warn "Ensure MySQL allows connections from Docker network:"
        log_warn "  1. Edit /etc/mysql/mysql.conf.d/mysqld.cnf"
        log_warn "     Set: bind-address = 0.0.0.0"
        log_warn "  2. Grant access:"
        log_warn "     GRANT ALL ON parking_sistem.* TO 'smartparking'@'172.%' IDENTIFIED BY 'password';"
        log_warn "     FLUSH PRIVILEGES;"
        log_warn "  3. Restart MySQL: sudo systemctl restart mysql"
    fi

    log_ok "Setup complete!"
    log_info "Next steps:"
    log_info "  1. Edit ${ENV_FILE}"
    log_info "  2. Configure MySQL access for Docker"
    log_info "  3. Run: ./deploy.sh deploy"
}

# ---------- Deploy ----------
cmd_deploy() {
    log_info "=== Deploying Smart Parking IoT ==="
    check_prerequisites

    cd "${PROJECT_DIR}/src"

    # Pull latest code
    log_info "Pulling latest code..."
    git fetch origin "${GIT_BRANCH}"
    git reset --hard "origin/${GIT_BRANCH}"

    # Copy env file to build context
    cp "${ENV_FILE}" "${PROJECT_DIR}/src/.env.production"

    # Build Docker images
    log_info "Building Docker images..."
    docker compose -f docker-compose.yml build --no-cache

    # Stop existing containers (graceful)
    log_info "Stopping existing containers..."
    docker compose -f docker-compose.yml down --timeout 30 2>/dev/null || true

    # Copy public assets to shared volume
    log_info "Syncing public assets..."
    docker compose -f docker-compose.yml run --rm --no-deps app sh -c "cp -r /var/www/html/public/* /opt/public/ 2>/dev/null || true" 2>/dev/null || true

    # Start containers
    log_info "Starting containers..."
    docker compose -f docker-compose.yml up -d

    # Wait for app to be healthy
    log_info "Waiting for application to be healthy..."
    sleep 5
    timeout 60 bash -c 'until docker inspect --format="{{.State.Health.Status}}" smartparking-app 2>/dev/null | grep -q "healthy"; do sleep 2; echo -n "."; done' || {
        log_warn "Health check timeout — checking logs..."
        docker logs smartparking-app --tail 20
    }

    # Run migrations
    log_info "Running database migrations..."
    docker exec smartparking-app php artisan migrate --force

    # Sync public assets to shared volume
    log_info "Syncing public assets to Nginx volume..."
    docker cp smartparking-app:/var/www/html/public/. "${PROJECT_DIR}/public/"
    sudo chown -R www-data:www-data "${PROJECT_DIR}/public"

    log_ok "Deployment complete!"
    cmd_status
}

# ---------- Update (Zero-downtime) ----------
cmd_update() {
    log_info "=== Updating Smart Parking IoT ==="
    check_prerequisites

    cd "${PROJECT_DIR}/src"

    # Create backup
    local backup_tag
    backup_tag=$(date +%Y%m%d_%H%M%S)
    log_info "Creating backup (tag: ${backup_tag})..."
    docker images smartparking-app --format "{{.ID}}" | head -1 | xargs -I{} docker tag {} "smartparking-app:backup-${backup_tag}" 2>/dev/null || true

    # Pull latest code
    log_info "Pulling latest code..."
    git fetch origin "${GIT_BRANCH}"
    git reset --hard "origin/${GIT_BRANCH}"

    # Copy env file
    cp "${ENV_FILE}" "${PROJECT_DIR}/src/.env.production"

    # Rebuild images
    log_info "Building new images..."
    docker compose -f docker-compose.yml build

    # Rolling restart: restart services one by one
    log_info "Restarting services (rolling update)..."

    # Restart app first
    docker compose -f docker-compose.yml up -d --no-deps app
    sleep 5

    # Run migrations
    log_info "Running migrations..."
    docker exec smartparking-app php artisan migrate --force

    # Clear and rebuild caches
    log_info "Rebuilding caches..."
    docker exec smartparking-app php artisan config:cache
    docker exec smartparking-app php artisan route:cache
    docker exec smartparking-app php artisan view:cache
    docker exec smartparking-app php artisan event:cache

    # Restart remaining services
    docker compose -f docker-compose.yml up -d --no-deps reverb
    docker compose -f docker-compose.yml up -d --no-deps queue
    docker compose -f docker-compose.yml up -d --no-deps cron

    # Sync public assets
    docker cp smartparking-app:/var/www/html/public/. "${PROJECT_DIR}/public/"
    sudo chown -R www-data:www-data "${PROJECT_DIR}/public"

    # Restart nginx last
    docker compose -f docker-compose.yml up -d --no-deps nginx

    # Queue restart signal
    docker exec smartparking-app php artisan queue:restart

    log_ok "Update complete!"
    cmd_status
}

# ---------- Rollback ----------
cmd_rollback() {
    log_info "=== Rolling back ==="

    # List available backups
    local backups
    backups=$(docker images "smartparking-app" --format "{{.Tag}}" | grep "backup-" | sort -r)

    if [ -z "$backups" ]; then
        log_error "No backup images found"
        exit 1
    fi

    log_info "Available backups:"
    echo "$backups" | head -5

    local latest_backup
    latest_backup=$(echo "$backups" | head -1)
    log_info "Rolling back to: ${latest_backup}"

    # Tag backup as latest
    docker tag "smartparking-app:${latest_backup}" smartparking-app:latest

    # Restart all services
    cd "${PROJECT_DIR}/src"
    docker compose -f docker-compose.yml up -d

    log_ok "Rollback to ${latest_backup} complete!"
}

# ---------- Status ----------
cmd_status() {
    log_info "=== Container Status ==="
    docker compose -f "${COMPOSE_FILE}" ps -a 2>/dev/null || \
        docker ps -a --filter "name=smartparking" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

    echo ""
    log_info "=== Resource Usage ==="
    docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.NetIO}}" \
        $(docker ps -q --filter "name=smartparking") 2>/dev/null || true
}

# ---------- Logs ----------
cmd_logs() {
    local service="${1:-}"
    local lines="${2:-100}"

    if [ -z "$service" ]; then
        log_info "Available services: app, reverb, queue, cron, nginx"
        log_info ""
        log_info "=== Recent logs (all services) ==="
        cd "${PROJECT_DIR}/src"
        docker compose -f docker-compose.yml logs --tail "$lines"
    else
        case "$service" in
            app)
                log_info "=== PHP-FPM / Laravel Logs ==="
                docker logs smartparking-app --tail "$lines" -f
                ;;
            reverb)
                log_info "=== Reverb WebSocket Logs ==="
                docker logs smartparking-reverb --tail "$lines" -f
                ;;
            queue)
                log_info "=== Queue Worker Logs ==="
                docker logs smartparking-queue --tail "$lines" -f
                ;;
            cron)
                log_info "=== Cron / Scheduler Logs ==="
                docker logs smartparking-cron --tail "$lines" -f
                ;;
            nginx)
                log_info "=== Nginx Logs ==="
                docker logs smartparking-nginx --tail "$lines" -f
                ;;
            laravel)
                log_info "=== Laravel Application Log ==="
                docker exec smartparking-app tail -f -n "$lines" /var/www/html/storage/logs/laravel.log
                ;;
            *)
                log_error "Unknown service: $service"
                log_info "Available: app, reverb, queue, cron, nginx, laravel"
                exit 1
                ;;
        esac
    fi
}

# ---------- Shell ----------
cmd_shell() {
    log_info "Opening shell in smartparking-app..."
    docker exec -it smartparking-app /bin/sh
}

# ---------- Artisan ----------
cmd_artisan() {
    if [ $# -eq 0 ]; then
        log_error "Usage: ./deploy.sh artisan <command> [args...]"
        exit 1
    fi
    docker exec smartparking-app php artisan "$@"
}

# ---------- Migrate ----------
cmd_migrate() {
    log_info "Running database migrations..."
    docker exec smartparking-app php artisan migrate --force
    log_ok "Migrations complete!"
}

# ---------- Cache ----------
cmd_cache() {
    log_info "Rebuilding Laravel caches..."
    docker exec smartparking-app php artisan config:cache
    docker exec smartparking-app php artisan route:cache
    docker exec smartparking-app php artisan view:cache
    docker exec smartparking-app php artisan event:cache
    log_ok "All caches rebuilt!"
}

# ---------- Cache Clear ----------
cmd_cache_clear() {
    log_info "Clearing all Laravel caches..."
    docker exec smartparking-app php artisan config:clear
    docker exec smartparking-app php artisan route:clear
    docker exec smartparking-app php artisan view:clear
    docker exec smartparking-app php artisan event:clear
    docker exec smartparking-app php artisan cache:clear
    log_ok "All caches cleared!"
}

# ---------- Restart ----------
cmd_restart() {
    local service="${1:-}"

    if [ -z "$service" ]; then
        log_info "Restarting all containers..."
        cd "${PROJECT_DIR}/src"
        docker compose -f docker-compose.yml restart
    else
        log_info "Restarting ${service}..."
        docker restart "smartparking-${service}"
    fi

    log_ok "Restart complete!"
}

# ---------- Cleanup ----------
cmd_cleanup() {
    log_info "Cleaning up Docker resources..."

    # Remove dangling images
    docker image prune -f

    # Remove old backup images (keep last 3)
    local old_backups
    old_backups=$(docker images "smartparking-app" --format "{{.Tag}}" | grep "backup-" | sort -r | tail -n +4)
    for tag in $old_backups; do
        log_info "Removing old backup: smartparking-app:${tag}"
        docker rmi "smartparking-app:${tag}" 2>/dev/null || true
    done

    log_ok "Cleanup complete!"
}

# ---------- Main ----------
case "${1:-help}" in
    setup)      cmd_setup ;;
    deploy)     cmd_deploy ;;
    update)     cmd_update ;;
    rollback)   cmd_rollback ;;
    status)     cmd_status ;;
    logs)       shift; cmd_logs "$@" ;;
    shell)      cmd_shell ;;
    artisan)    shift; cmd_artisan "$@" ;;
    migrate)    cmd_migrate ;;
    cache)      cmd_cache ;;
    cache-clear) cmd_cache_clear ;;
    restart)    shift; cmd_restart "$@" ;;
    cleanup)    cmd_cleanup ;;
    help|*)
        echo ""
        echo "Smart Parking IoT — Deployment Manager"
        echo "======================================="
        echo ""
        echo "Usage: $0 <command> [options]"
        echo ""
        echo "Commands:"
        echo "  setup          Initial server setup (run once)"
        echo "  deploy         Full deployment (build + start + migrate)"
        echo "  update         Update application (rebuild + rolling restart)"
        echo "  rollback       Rollback to previous version"
        echo "  status         Show container status & resource usage"
        echo "  logs [svc]     View logs (app|reverb|queue|cron|nginx|laravel)"
        echo "  shell          Open shell in app container"
        echo "  artisan <cmd>  Run artisan command in container"
        echo "  migrate        Run database migrations"
        echo "  cache          Rebuild all Laravel caches"
        echo "  cache-clear    Clear all Laravel caches"
        echo "  restart [svc]  Restart all or specific service"
        echo "  cleanup        Remove old images and backups"
        echo ""
        ;;
esac
