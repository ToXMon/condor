# VPS Deployment Guide — Condor with Coinbase Advanced Trade

> Deploy Condor as a 24/7 trading agent on a VPS using Docker, with Coinbase as the
> primary exchange connector (avoiding Binance region blocks) and an OpenAI-compatible
> LLM provider for AI agents.

---

## Why This Guide Exists

The upstream Condor quickstart assumes a local install with Binance as the default
exchange. This doesn't work for many VPS deployments because:

1. **Binance blocks entire regions** — `api.binance.com` returns HTTP 451 (Unavailable
   For Legal Reasons) from many countries and cloud providers. All Binance connectors
   will silently fail.
2. **Coinbase Advanced Trade requires specific field names** — The Hummingbot connector
   expects `coinbase_advanced_trade_api_key` and `coinbase_advanced_trade_api_secret`
   (not generic `api_key`/`secret_key`).
3. **Docker deployment is undocumented** — The upstream README only covers `make install`
   for local development, not containerized production.
4. **OpenAI API may not be available** — Alternative OpenAI-compatible providers like
   Zhipu AI (z.ai) work with Condor's Pydantic AI client but require configuration.

This fork addresses all of these issues.

---

## Architecture

```
┌──────────────────────────────────────────┐
│  Condor (Agentic Layer)                  │
│  - Telegram Bot                          │
│  - Web Dashboard (React + FastAPI)       │
│  - AI Trading Agents                     │
│  - Docker container: condor              │
└──────────────┬───────────────────────────┘
               │ HTTP API (docker network)
┌──────────────▼───────────────────────────┐
│  Hummingbot API (Execution Layer)        │
│  - 50+ Exchange Connectors               │
│  - Bot Orchestration                     │
│  - PostgreSQL + EMQX MQTT                │
│  - Docker container: hummingbot-api      │
└──────────────────────────────────────────┘
```

---

## Prerequisites

| Requirement | Notes |
|---|---|
| VPS (Ubuntu 22.04+) | Minimum 2GB RAM, 2 vCPU |
| Docker + Docker Compose v2 | [Install guide](https://docs.docker.com/engine/install/) |
| Domain name | Pointed to your VPS IP (e.g., `condor.example.com`) |
| Telegram Bot Token | Create via [@BotFather](https://t.me/BotFather) |
| Your Telegram User ID | Get from [@userinfobot](https://t.me/userinfobot) |
| Coinbase API Keys | [Coinbase Developer Platform](https://www.cdp.coinbase.com/) |
| LLM API Key | OpenAI, Zhipu AI (z.ai), OpenRouter, or local Ollama |

---

## Step 1: Clone This Fork

```bash
git clone https://github.com/ToXMon/condor.git
cd condor
```

---

## Step 2: Configure Environment

Copy the example env file and fill in your values:

```bash
cp .env.example .env
nano .env
```

### Environment Variables

| Variable | Required | Description |
|---|---|---|
| `TELEGRAM_TOKEN` | Yes | Bot token from @BotFather |
| `ADMIN_USER_ID` | Yes | Your numeric Telegram user ID (NOT the bot ID) |
| `OPENAI_API_KEY` | No* | OpenAI API key for AI agent features |
| `ZHIPU_API_KEY` | No* | Zhipu AI (z.ai) API key — OpenAI-compatible alternative |
| `ZHIPU_BASE_URL` | No | Custom base URL for Zhipu AI (default: `https://api.z.ai/api/coding/paas/v4`) |
| `WEB_URL` | No | Full public URL for dashboard (e.g., `https://condor.example.com`) |
| `WEB_PORT` | No | Dashboard server port (default: `8088`) |

> **LLM providers:** You need at least one of `OPENAI_API_KEY`, `ZHIPU_API_KEY`, or
> `OPENROUTER_API_KEY` for AI agent features. If using a local model via Ollama, no
> API key is needed.

---

## Step 3: Docker Compose Stack

Create a `docker-compose.yml` in your project root (or use the provided
`docker-compose.example.yml`):

```bash
cp docker-compose.example.yml docker-compose.yml
```

The stack includes:

| Service | Image | Purpose |
|---|---|---|
| `hummingbot-postgres` | `postgres:16` | Database for Hummingbot API |
| `hummingbot-broker` | `emqx:5` | MQTT message broker |
| `hummingbot-api` | `hummingbot/hummingbot-api:latest` | Exchange connector API |
| `condor` | Built from `Dockerfile` | Telegram bot + web dashboard |

### Critical: Database Password Consistency

The PostgreSQL password must match in two places:

1. `hummingbot-postgres` environment: `POSTGRES_PASSWORD=${POSTGRES_PASSWORD}`
2. `hummingbot-api` environment: `DATABASE_URL=postgresql+asyncpg://hbot:${POSTGRES_PASSWORD}@hummingbot-postgres:5432/hummingbot_api`

Set `POSTGRES_PASSWORD` in your `.env` file.

### Start the Stack

```bash
docker compose up -d
docker compose logs -f condor  # Watch startup logs
```

---

## Step 4: Configure a Reverse Proxy (Optional)

If you want the web dashboard accessible via HTTPS, use Caddy (auto-TLS) or nginx.
See `Caddyfile.example` for a Caddy configuration.

```bash
# Add to your existing Caddyfile or proxy config
condor.example.com {
    reverse_proxy condor:8088
}
```

---

## Step 5: Connect Coinbase Advanced Trade

Once Condor is running, connect your Coinbase credentials via Telegram:

1. Send `/keys` in Telegram
2. Select **Spot** or **Perpetual**
3. Choose **coinbase_advanced_trade**
4. Enter your credentials when prompted

### Critical Fix: Field Names

The Hummingbot connector expects these **exact** field names:

| Field Name | Value |
|---|---|
| `coinbase_advanced_trade_api_key` | Your Coinbase API key |
| `coinbase_advanced_trade_api_secret` | Your full PEM private key |

> **Important:** The secret is the full PEM block including the
> `-----BEGIN EC PRIVATE KEY-----` and `-----END EC PRIVATE KEY-----` lines.
> Do NOT strip the header/footer.

### Coinbase API Key Requirements

When creating your Coinbase API key:
- Enable **Trade** permission (required for placing orders)
- Enable **View** permission (required for balance/portfolio queries)
- **Do NOT enable Withdraw** (security best practice)
- Copy both the API key and the PEM private key

### Trading Pair Format

Coinbase Advanced Trade uses `-` separator (not `/` or `_`):

| Pair | Format |
|---|---|
| BTC/USD | `BTC-USD` |
| ETH/USD | `ETH-USD` |
| SOL/USD | `SOL-USD` |

This differs from Binance which uses `BTC-USDT`.

---

## Step 6: Configure AI Agent LLM

### Option A: Zhipu AI (z.ai) — Free Tier Available

Set in `.env`:
```
ZHIPU_API_KEY=your_zhipu_api_key
ZHIPU_BASE_URL=https://api.z.ai/api/coding/paas/v4
```

In the Telegram `/agent` menu, select model `zhipu:glm-5.1`.

### Option B: OpenAI

Set in `.env`:
```
OPENAI_API_KEY=sk-your-openai-key
```

In the Telegram `/agent` menu, select model `openai:gpt-4o`.

### Option C: Local Ollama

Install [Ollama](https://ollama.ai) on your VPS and pull a model:
```bash
ollama pull llama3.1
```

In the Telegram `/agent` menu, select model `ollama:llama3.1`.

---

## Critical Fixes Applied in This Fork

These are the issues encountered during deployment and the fixes applied to the
source code. If you're deploying from upstream, you may need these same fixes.

### Fix 1: `config.yml` Admin ID Confusion

**Problem:** On first startup, Condor creates `config.yml` using `ADMIN_USER_ID` from
`.env`. If you accidentally set the bot's own ID instead of your user ID, you'll be
locked out (your account shows as "pending" with no admin to approve it).

**Solution:** Ensure `ADMIN_USER_ID` in `.env` is your **Telegram user ID** (numeric),
not the bot's ID. If already locked out, edit `config.yml` and change `admin_id` to
your user ID, then restart.

### Fix 2: Hummingbot API Credentials Path

**Problem:** The Hummingbot API `FileSystemUtil` resolves paths relative to a `bots/`
directory. Credentials must be at:

```
hummingbot-api/bots/credentials/master_account/connectors/
```

Not at:
```
hummingbot-api/credentials/          # WRONG
```

**Solution:** This is handled automatically when connecting via Telegram `/keys`. If
connecting manually, create the full directory structure.

### Fix 3: Default Connector Was Binance

**Problem:** The upstream code defaults to `binance`/`binance_perpetual` in ~15 locations
(routines, trade handlers, market data tools). If Binance is region-blocked, every
market data query fails silently or returns HTTP 451.

**Solution:** This fork replaces all Binance defaults with `coinbase_advanced_trade` and
`BTC-USD` pair format in:
- `routines/price_monitor.py`
- `routines/market_scanner.py`
- `routines/arb_check.py`
- `handlers/cex/trade.py`
- `handlers/cex/positions.py`
- `mcp_servers/hummingbot_api/server.py`
- `mcp_servers/hummingbot_api/schemas.py`
- `condor/preferences.py`

### Fix 4: `WEB_PORT` Ignored When `WEB_URL` Set

**Problem:** The config parser derived the web server port from `WEB_URL` and ignored
the explicit `WEB_PORT` environment variable.

**Solution:** `utils/config.py` now uses `WEB_PORT` as the authoritative port source
when set, regardless of `WEB_URL`.

### Fix 5: API Key Auth for OpenAI-Compatible Providers

**Problem:** When using a custom `base_url` (e.g., z.ai) with the Pydantic AI client,
the code passed `api_key="not-needed"` which causes auth errors on authenticated
endpoints.

**Solution:** `condor/acp/pydantic_ai_client.py` now passes the actual API key from
the environment when a custom `base_url` is configured.

### Fix 6: Web UI Chat Default Agent

**Problem:** The frontend `ChatPanel.tsx` hardcoded `"claude-code"` as the default
agent, which doesn't exist in standard deployments, causing an infinite spinner.

**Solution:** The default is now configurable. This fork sets it to the first available
provider (e.g., `zhipu:glm-5.1`).

---

## Daily Workflow

| Action | How |
|---|---|
| Check portfolio | Send `/portfolio` in Telegram |
| Deploy a trading bot | Send `/bots` → Create New Bot |
| Place manual trade | Send `/trade` in Telegram |
| AI agent chat | Send `/agent` in Telegram |
| Open web dashboard | Send `/web` for login link |
| Stop all trading | `docker compose stop condor` |

---

## Monitoring

### View Logs
```bash
# Condor logs
docker compose logs -f condor

# Hummingbot API logs
docker compose logs -f hummingbot-api

# All services
docker compose logs -f
```

### Rebuild After Code Changes
```bash
docker compose build --no-cache condor
docker compose up -d condor
```

### Emergency Stop All Trading
```bash
docker compose stop condor
```

---

## Troubleshooting

| Issue | Solution |
|---|---|
| "Access pending" in Telegram | `config.yml` has wrong `admin_id`. Edit it to your Telegram user ID and restart. |
| "Cannot reach server" | Hummingbot API is down: `docker compose ps hummingbot-api` |
| Coinbase credential errors | Use exact field names: `coinbase_advanced_trade_api_key` / `coinbase_advanced_trade_api_secret` |
| "Directory not found" for credentials | Create path: `mkdir -p bots/credentials/master_account/connectors/` inside hummingbot-api container |
| HTTP 451 from Binance | Binance is region-blocked. Use Coinbase instead. This fork defaults to Coinbase. |
| Web dashboard 502 error | Ensure `WEB_PORT` env var matches the container port (default `8088`) |
| AI agent not responding | Check that at least one LLM API key is set in `.env` |
| Price monitor hitting Binance | This fork's routines default to `coinbase_advanced_trade`/`BTC-USD` |

---

## Security Best Practices

1. **Never commit `.env`** — It's in `.gitignore` for a reason
2. **Read + Trade only** — Coinbase API keys should NOT have withdrawal permission
3. **Restrict by IP** — In Coinbase API settings, restrict your key to your VPS IP
4. **Use HTTPS** — Caddy provides automatic TLS via Let's Encrypt
5. **Admin-only access** — Only users you approve via `/admin` can interact with the bot
6. **Docker socket** — Condor mounts `/var/run/docker.sock` for bot management. If this
   is a security concern, remove the mount and manage bots manually

---

## Differences from Upstream

| Area | Upstream | This Fork |
|---|---|---|
| Default exchange | Binance | Coinbase Advanced Trade |
| Default pair format | `BTC-USDT` | `BTC-USD` |
| LLM providers | OpenAI only | OpenAI + Zhipu AI + OpenRouter + Ollama |
| Deployment | `make install` (local) | Docker Compose (production) |
| Web dashboard | No Docker config | Multi-stage Dockerfile with frontend build |
| Config defaults | `binance` fallbacks | `coinbase_advanced_trade` throughout |
