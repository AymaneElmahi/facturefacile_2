DOCKER_NODE = docker run --rm -v $(PWD):/app -w /app node:20-alpine
DOCKER_PSQL = docker run --rm -v $(PWD):/app -w /app postgres:16-alpine

# ── Dev ────────────────────────────────────────────────────────────────────────
.PHONY: dev
dev:
	docker compose up

.PHONY: dev-build
dev-build:
	docker compose up --build

.PHONY: stop
stop:
	docker compose down

# ── Database ───────────────────────────────────────────────────────────────────
.PHONY: db-migrate
db-migrate: _require-db-url
	@echo "Applying migrations..."
	@for f in supabase/migrations/*.sql; do \
		echo "  → $$f"; \
		$(DOCKER_PSQL) psql "$(DATABASE_URL)" -f "$$f" || exit 1; \
	done
	@echo "Done."

.PHONY: db-status
db-status: _require-db-url
	@$(DOCKER_PSQL) psql "$(DATABASE_URL)" -c "\dt public.*" -c "\dn"

.PHONY: db-console
db-console: _require-db-url
	docker run --rm -it -v $(PWD):/app -w /app postgres:16-alpine \
		psql "$(DATABASE_URL)"

# ── Tests ──────────────────────────────────────────────────────────────────────
.PHONY: test
test:
	$(DOCKER_NODE) npx vitest run

.PHONY: test-watch
test-watch:
	docker run --rm -it -v $(PWD):/app -w /app node:20-alpine npx vitest

.PHONY: test-coverage
test-coverage:
	$(DOCKER_NODE) npx vitest run --coverage

# ── Build ──────────────────────────────────────────────────────────────────────
.PHONY: build
build:
	$(DOCKER_NODE) npx next build

.PHONY: typecheck
typecheck:
	$(DOCKER_NODE) npx tsc --noEmit

# ── Helpers ────────────────────────────────────────────────────────────────────
.PHONY: _require-db-url
_require-db-url:
	@test -n "$(DATABASE_URL)" || \
		(echo "ERROR: DATABASE_URL is not set. Copy .env.example → .env.local and fill in the value."; exit 1)

# Load .env.local automatically if it exists
-include .env.local
export
