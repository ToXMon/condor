# ──────────────────────────────────────────────
# Condor Dockerfile
# Multi-stage: Node frontend build → Python runtime
# ──────────────────────────────────────────────

# ── Stage 1: Build frontend ──
FROM node:20-slim AS frontend-builder
WORKDIR /app/frontend
COPY frontend/package*.json ./
RUN npm ci
COPY frontend/ ./
RUN npm run build

# ── Stage 2: Python runtime ──
FROM python:3.12-slim
WORKDIR /app

# Install system dependencies (git for uv VCS deps, chromium for kaleido charts)
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl ca-certificates git chromium \
    && rm -rf /var/lib/apt/lists/*

# Install uv package manager
RUN pip install --no-cache-dir uv

# Copy Python project metadata
COPY pyproject.toml uv.lock ./

# Copy source code
COPY condor/ ./condor/
COPY handlers/ ./handlers/
COPY routines/ ./routines/
COPY utils/ ./utils/
COPY mcp_servers/ ./mcp_servers/
COPY assistants/ ./assistants/
COPY config_manager.py main.py ./

# Copy built frontend dist from Stage 1
COPY --from=frontend-builder /app/frontend/dist ./frontend/dist

# Install Python dependencies (production only)
RUN uv sync --no-dev

# Create data directory for persistence
RUN mkdir -p /app/data /app/reports

# Health check — the SPA fallback serves index.html for all routes
HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
    CMD curl -f http://localhost:8088/ || exit 1

EXPOSE 8088

CMD ["uv", "run", "python", "main.py"]
