.PHONY: help build build-arm64 build-amd64 build-multiarch up down restart logs ps shell clean init-volumes init-db health-check backup

# Get current user ID for proper file permissions
CALLER_UID := $(shell id -u)
CALLER_GID := $(shell id -g)

help:
	@echo ""
	@echo "Archivematica Production - Docker Management"
	@echo "============================================"
	@echo ""
	@echo "SETUP & INITIALIZATION:"
	@echo "  make init-volumes         Create external Docker volumes"
	@echo "  make build                Build Docker images (native architecture)"
	@echo "  make build-arm64          Build for ARM64 (Apple Silicon, ARM servers)"
	@echo "  make build-amd64          Build for AMD64 (Intel/AMD servers)"
	@echo "  make build-multiarch      Build for both arm64 and amd64"
	@echo "  make up                   Start all services"
	@echo ""
	@echo "OPERATIONS:"
	@echo "  make down                 Stop and remove containers (data persists)"
	@echo "  make restart              Restart all services"
	@echo "  make logs                 View logs from all services"
	@echo "  make ps                   Show service status"
	@echo ""
	@echo "DATABASE:"
	@echo "  make init-db              Initialize databases and run migrations"
	@echo "  make db-shell             Open MySQL shell"
	@echo ""
	@echo "MONITORING:"
	@echo "  make health-check         Check health of all services"
	@echo "  make logs-dashboard       View Dashboard logs only"
	@echo "  make logs-mcp-server      View MCP Server logs only"
	@echo "  make logs-mcp-client      View MCP Client logs only"
	@echo ""
	@echo "CONTAINERS:"
	@echo "  make shell-dashboard      Open bash in Dashboard container"
	@echo "  make shell-mcp-server     Open bash in MCP Server container"
	@echo "  make shell-mcp-client     Open bash in MCP Client container"
	@echo ""
	@echo "MAINTENANCE:"
	@echo "  make backup               Create manual backup"
	@echo "  make clean                Stop services and remove containers"
	@echo "  make clean-volumes        Remove all volumes (DESTRUCTIVE)"
	@echo ""
	@echo "DJANGO MANAGEMENT:"
	@echo "  make manage-dashboard ARG=<command>    Run Django manage.py on Dashboard"
	@echo "  make manage-storage-service ARG=<command>  Run Django manage.py on Storage Service"
	@echo ""

# ==============================================================================
# INITIALIZATION & SETUP
# ==============================================================================

init-volumes:
	@echo "Creating external Docker volumes..."
	@docker volume create am-pipeline-prod-data 2>/dev/null || echo "Volume am-pipeline-prod-data already exists"
	@docker volume create am-storage-locations-prod-data 2>/dev/null || echo "Volume am-storage-locations-prod-data already exists"
	@echo "✓ Volumes created/verified"

build: init-volumes
	@echo "Building Archivematica production Docker images..."
	@echo "This may take 5-10 minutes on first build..."
	@docker compose -f docker-compose.yml build --no-cache
	@echo "✓ Build complete"

build-arm64:
	@echo "Building for ARM64 (Apple Silicon, ARM servers)..."
	@docker buildx build \
		--platform linux/arm64 \
		--build-arg UBUNTU_VERSION=$${UBUNTU_VERSION:-24.04} \
		--build-arg PYTHON_VERSION=$${PYTHON_VERSION:-3.10} \
		--build-arg USER_ID=$${USER_ID:-1000} \
		--build-arg GROUP_ID=$${GROUP_ID:-1000} \
		--target archivematica-mcp-server \
		-t archivematica-mcp-server:prod-latest \
		-f Dockerfile \
		../
	@echo "✓ ARM64 build complete"

build-amd64:
	@echo "Building for AMD64 (Intel/AMD servers)..."
	@docker buildx build \
		--platform linux/amd64 \
		--build-arg UBUNTU_VERSION=$${UBUNTU_VERSION:-24.04} \
		--build-arg PYTHON_VERSION=$${PYTHON_VERSION:-3.10} \
		--build-arg USER_ID=$${USER_ID:-1000} \
		--build-arg GROUP_ID=$${GROUP_ID:-1000} \
		--target archivematica-mcp-server \
		-t archivematica-mcp-server:prod-latest \
		-f Dockerfile \
		../
	@echo "✓ AMD64 build complete"

build-multiarch:
	@echo "Building for both ARM64 and AMD64 (requires buildx)..."
	@docker buildx build \
		--platform linux/amd64,linux/arm64 \
		--build-arg UBUNTU_VERSION=$${UBUNTU_VERSION:-24.04} \
		--build-arg PYTHON_VERSION=$${PYTHON_VERSION:-3.10} \
		--build-arg USER_ID=$${USER_ID:-1000} \
		--build-arg GROUP_ID=$${GROUP_ID:-1000} \
		--target archivematica-mcp-server \
		-t archivematica-mcp-server:prod-latest \
		-f Dockerfile \
		../
	@echo "✓ Multi-architecture build complete"

up: init-volumes
	@echo "Starting Archivematica services..."
	@docker compose -f docker-compose.yml up -d
	@echo "⏳ Waiting for services to be ready (30 seconds)..."
	@sleep 30
	@echo "✓ Services started. Checking status..."
	@docker compose -f docker-compose.yml ps

down:
	@echo "Stopping Archivematica services..."
	@docker compose -f docker-compose.yml down
	@echo "✓ Services stopped (data persists in volumes)"

restart:
	@echo "Restarting Archivematica services..."
	@docker compose -f docker-compose.yml restart
	@echo "✓ Services restarted"

# ==============================================================================
# DATABASE OPERATIONS
# ==============================================================================

# init-db:
# 	@echo "Initializing Archivematica databases..."
# 	@echo "Waiting for MySQL to be ready..."
# 	@docker compose exec -T mysql bash -c 'until mysqladmin ping -h localhost -u root -p$${MYSQL_ROOT_PASSWORD} >/dev/null 2>&1; do echo "waiting..."; sleep 2; done'
# 	@echo "MySQL is ready. Running migrations..."
# 	@docker compose exec -T archivematica-dashboard bash -c 'pyenv exec python3 -m archivematica.dashboard.manage migrate --noinput'
# 	@docker compose exec -T archivematica-dashboard bash -c 'pyenv exec python3 -m archivematica.dashboard.manage install --username=admin --password=admin --email=admin@localhost --org-name=default --org-id=default --api-key=test --ss-url=http://archivematica-storage-service:8000 --ss-user=admin --ss-api-key=test --site-url=http://localhost'
# 	@echo "✓ Database initialization complete"

init-db:
	@echo "Initializing Archivematica databases..."
	@echo "Waiting for MySQL to be ready..."
	@docker compose exec -T mysql bash -c 'until mysqladmin ping -h localhost -u root -p$${MYSQL_ROOT_PASSWORD} >/dev/null 2>&1; do echo "waiting..."; sleep 2; done'
	@echo "MySQL is ready. Running migrations..."
	@docker compose run --rm --entrypoint="" archivematica-dashboard pyenv exec python3 -m archivematica.dashboard.manage migrate --noinput
	@docker compose run --rm --entrypoint="" archivematica-storage-service pyenv exec python3 -m archivematica.storage_service.storage_service.manage migrate --noinput
	@docker compose run --rm --entrypoint="" archivematica-dashboard pyenv exec python3 -m archivematica.dashboard.manage install --username=admin --password=admin --email=admin@localhost --org-name=default --org-id=default --api-key=test --ss-url=http://archivematica-storage-service:8000 --ss-user=admin --ss-api-key=test --site-url=http://localhost
	@echo "✓ Database initialization complete"

db-shell:
	@docker compose exec -it mysql bash

# ==============================================================================
# MONITORING & TROUBLESHOOTING
# ==============================================================================

ps:
	@docker compose -f docker-compose.yml ps

health-check:
	@echo "Checking service health..."
	@echo ""
	@echo "MySQL:"
	@docker compose exec mysql bash -c 'mysqladmin ping -h localhost -u root -p$${MYSQL_ROOT_PASSWORD} >/dev/null 2>&1 && echo "  ✓ Healthy" || echo "  ✗ Unhealthy"'
	@echo ""
	@echo "Elasticsearch:"
	@curl -s http://localhost:9200/_cluster/health 2>/dev/null | grep -q "status" && echo "  ✓ Healthy" || echo "  ✗ Unhealthy"
	@echo ""
	@echo "Gearman:"
	@docker compose exec gearmand gearadmin --host=localhost --port=4730 --status >/dev/null 2>&1 && echo "  ✓ Healthy" || echo "  ✗ Unhealthy"
	@echo ""
	@echo "Dashboard:"
	@curl -s http://localhost:8000/ | head -c 1 >/dev/null 2>&1 && echo "  ✓ Healthy" || echo "  ✗ Unhealthy"
	@echo ""

logs:
	@docker compose -f docker-compose.yml logs -f

logs-dashboard:
	@docker compose -f docker-compose.yml logs -f archivematica-dashboard

logs-mcp-server:
	@docker compose -f docker-compose.yml logs -f archivematica-mcp-server

logs-mcp-client:
	@docker compose -f docker-compose.yml logs -f archivematica-mcp-client

logs-mysql:
	@docker compose -f docker-compose.yml logs -f mysql

logs-elasticsearch:
	@docker compose -f docker-compose.yml logs -f elasticsearch

logs-nginx:
	@docker compose -f docker-compose.yml logs -f nginx

# ==============================================================================
# CONTAINER ACCESS
# ==============================================================================

shell-dashboard:
	@docker compose exec -it archivematica-dashboard bash

shell-mcp-server:
	@docker compose exec -it archivematica-mcp-server bash

shell-mcp-client:
	@docker compose exec -it archivematica-mcp-client bash

shell-storage-service:
	@docker compose exec -it archivematica-storage-service bash

shell-mysql:
	@docker compose exec -it mysql bash

shell-elasticsearch:
	@docker compose exec -it elasticsearch sh

# ==============================================================================
# DJANGO MANAGEMENT
# ==============================================================================

manage-dashboard:
	@docker compose exec -it archivematica-dashboard bash -c 'pyenv exec python3 -m archivematica.dashboard.manage $(ARG)'

manage-storage-service:
	@docker compose exec -it archivematica-storage-service bash -c 'pyenv exec python3 -m archivematica.storage_service.storage_service.manage $(ARG)'

# ==============================================================================
# MAINTENANCE & CLEANUP
# ==============================================================================

backup:
	@echo "Creating backup (stub - implement backup script)..."
	@echo "Backup path should be configured in .env"

clean:
	@echo "WARNING: This will stop and remove all containers!"
	@echo "Data in external volumes WILL persist."
	@read -p "Continue? [y/N] " -n 1 -r; \
	echo; \
	if [[ $$REPLY =~ ^[Yy]$$ ]]; then \
		docker compose -f docker-compose.yml down; \
		echo "✓ Cleanup complete"; \
	else \
		echo "Cleanup cancelled"; \
	fi

clean-volumes:
	@echo "⚠️  WARNING: This will DELETE all data in volumes!"
	@echo "This is DESTRUCTIVE and cannot be undone."
	@read -p "Type 'DELETE' to continue: " confirm; \
	if [ "$$confirm" = "DELETE" ]; then \
		docker compose -f docker-compose.yml down -v; \
		docker volume rm am-pipeline-prod-data 2>/dev/null || true; \
		docker volume rm am-storage-locations-prod-data 2>/dev/null || true; \
		echo "✓ All volumes deleted"; \
	else \
		echo "Operation cancelled"; \
	fi

# ==============================================================================
# QUICK START
# ==============================================================================

quickstart: init-volumes build up init-db
	@echo ""
	@echo "============================================"
	@echo "Archivematica is starting up!"
	@echo "============================================"
	@echo ""
	@echo "Dashboard:       http://localhost:8000"
	@echo "Storage Service: http://localhost:8001"
	@echo ""
	@echo "Default credentials: admin / admin"
	@echo ""
	@echo "Check status with: make ps"
	@echo "View logs with:    make logs"
	@echo ""
