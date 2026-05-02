# Deployment Spec — The Technical Details

> Read `ROADMAP.md` first for the strategy. This doc is the *how*.

---

## 1. Architecture (target state for the user study)

```
                ┌────────────────────────────────────────┐
                │  participant's phone (cellular or any  │
                │  WiFi anywhere in the world)           │
                └─────────────────┬──────────────────────┘
                                  │ HTTPS (TLS 1.2+)
                                  ▼
                  https://api.<your-domain>.com
                                  │
                                  ▼
                ┌────────────────────────────────────────┐
                │  EC2 t3.medium (Ubuntu 22.04 LTS)      │
                │  Elastic IP, IAM role attached         │
                │                                        │
                │  ┌──────────────────────────────────┐  │
                │  │ Caddy (reverse proxy + TLS)      │  │
                │  └────────────────┬─────────────────┘  │
                │                   │                    │
                │  ┌────────────────▼─────────────────┐  │
                │  │ FastAPI backend (Docker)         │  │
                │  │  - router agent                  │  │
                │  │  - info / companion / monitor    │  │
                │  └──────┬──────────────────┬────────┘  │
                │         │                  │           │
                └─────────┼──────────────────┼───────────┘
                          │                  │
                          ▼                  ▼
              ┌──────────────────┐  ┌──────────────────┐
              │ AWS Bedrock      │  │ Qdrant Cloud     │
              │ (via IAM role —  │  │ (free tier,      │
              │  no AWS keys)    │  │  API key auth)   │
              └──────────────────┘  └──────────────────┘
                          │
                          ▼
              ┌──────────────────┐
              │ Google Cloud     │
              │ (Maps, Routes,   │
              │  Places, STT,    │
              │  TTS — API key)  │
              └──────────────────┘
```

## 2. Phase A — Cloudflare Tunnel (development)

### Why Cloudflare Tunnel over ngrok

- **Free forever** with stable randomized subdomains via `trycloudflare.com`. ngrok's free tier gives a new URL on every restart, which forces the Flutter client's base URL to change too.
- **No account needed** for the quickstart `cloudflared` binary.
- **No bandwidth limits** worth caring about for two-person testing.

### Setup (Mac)

```bash
# Install cloudflared
brew install cloudflared

# Start your backend as usual
docker compose up -d

# In a new terminal, point a tunnel at your local backend port
cloudflared tunnel --url http://localhost:8000
```

The output prints a URL like `https://random-words-1234.trycloudflare.com`. That's your public backend for the next session. The tunnel dies when you kill the process — fine for development.

### Flutter side

Add a `BACKEND_URL` env var that the build script reads. During tunnel testing, set it to the trycloudflare URL. For production, set it to your real domain. Never hardcode either.

```dart
// lib/config/env.dart
class Env {
  static const backendUrl = String.fromEnvironment(
    'BACKEND_URL',
    defaultValue: 'http://localhost:8000',
  );
}
```

Build with `flutter run --dart-define=BACKEND_URL=https://random-words-1234.trycloudflare.com`.

### iOS App Transport Security

iOS blocks plain HTTP requests by default. The Cloudflare Tunnel URL is HTTPS so this is automatic. **For local Mac IP testing (the old setup), you'd need ATS exceptions in `Info.plist`** — once you're tunneling you can remove those. Cleaner.

### Stopping the tunnel

`Ctrl+C` in the terminal. The trycloudflare URL is gone forever. Next time you start, you get a new one — update the Flutter build accordingly. If this churn becomes painful, sign up for a free Cloudflare account and create a *named* tunnel that points at one of your Cloudflare-managed domains. Same URL forever, still free.

---

## 3. Phase B — EC2 deployment (user study)

### 3.1 Pick a region

Closest to where the user study will run. For Istanbul / Turkey: `eu-south-2` (Spain), `eu-central-1` (Frankfurt), or `me-central-1` (UAE) all give you sub-100ms RTT. **Pick one and stick with it** — Bedrock model availability varies by region, so the Bedrock and EC2 regions need to align. Verify your chosen Bedrock model is enabled in that region before provisioning anything else.

### 3.2 Provision the instance

Use the AWS console for the first time (the click-through is faster to learn from than Terraform when you're new):

- **AMI.** Ubuntu 22.04 LTS (free tier eligible).
- **Instance type.** t3.medium (2 vCPU, 4 GB RAM). Sufficient headroom for the FastAPI backend, multiple agent contexts, and the audio pipeline.
- **Storage.** 20 GB gp3 EBS volume.
- **Security group.** Inbound rules:
  - `22/tcp` from your IP only (SSH).
  - `80/tcp` from anywhere (Caddy uses this for HTTP→HTTPS redirect and ACME challenges).
  - `443/tcp` from anywhere (HTTPS).
  - **Do NOT open** the FastAPI port (8000) or Qdrant port (6333) directly. Caddy is the only public entry.
- **Key pair.** Create a new one. Save the .pem file somewhere you won't lose it.
- **Elastic IP.** Allocate one and attach it to the instance. Without this, the instance's public IP changes every restart and your domain breaks.

### 3.3 IAM role for Bedrock

This is the part most people skip and regret.

1. IAM → Roles → Create role.
2. Trusted entity: **EC2**.
3. Permissions: attach `AmazonBedrockFullAccess` for v1. Tighten to a custom policy with only the specific model and operations you need before the study (least privilege).
4. Name: `active-backend-role`.
5. Attach to the EC2 instance: instance → Actions → Security → Modify IAM role → select `active-backend-role`.

The Bedrock SDK on the instance now calls Bedrock with no credentials in code or env. The instance's role is its identity.

**To verify** (after SSH'ing in):

```bash
aws sts get-caller-identity
# Should show the role's ARN, not a user ARN.

# Then try a list-models call:
aws bedrock list-foundation-models --region <your-region>
```

### 3.4 Domain & DNS

Buy a domain (Namecheap, Porkbun, Cloudflare Registrar). Add a single A record:

```
api.<your-domain>.com  →  <elastic IP>
```

DNS propagation: usually 5–30 minutes. Verify with `dig api.<your-domain>.com`.

### 3.5 SSH in and prepare the box

```bash
ssh -i ~/.ssh/active-key.pem ubuntu@<elastic-ip>

# Install Docker + Compose plugin
sudo apt update && sudo apt upgrade -y
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | \
  sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
  https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable" | \
  sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# Let ubuntu user run docker without sudo
sudo usermod -aG docker ubuntu
# Log out and back in for the group change to take effect.

# Install AWS CLI (for verifying IAM role)
sudo apt install -y awscli
```

### 3.6 The compose file

`docker-compose.prod.yml` (lives at repo root, alongside the dev `docker-compose.yml`):

```yaml
services:
  backend:
    build: .
    restart: unless-stopped
    env_file: .env.production
    expose:
      - "8000"
    # No 'ports' — Caddy reaches it via Docker network only.
    depends_on:
      - caddy
    networks: [active-net]

  caddy:
    image: caddy:2-alpine
    restart: unless-stopped
    ports:
      - "80:80"
      - "443:443"
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
      - caddy_data:/data
      - caddy_config:/config
    networks: [active-net]

volumes:
  caddy_data:    # certs persist here. Don't delete this volume.
  caddy_config:

networks:
  active-net:
```

### 3.7 The Caddyfile

```caddy
api.<your-domain>.com {
    reverse_proxy backend:8000

    # Sensible request limits.
    request_body {
        max_size 10MB
    }

    # Log to a file for post-study analysis.
    log {
        output file /var/log/caddy/access.log {
            roll_size 50MB
            roll_keep 5
        }
    }
}
```

That's it. On first start, Caddy contacts Let's Encrypt, proves it owns the domain by serving an HTTP-01 challenge on port 80, gets a certificate, and serves HTTPS forever — auto-renewing. **You will never run a `certbot` command.**

### 3.8 Secrets — the `.env.production` file

```bash
# On the EC2 box, in the repo root:
cat > .env.production <<'EOF'
# Bedrock — no creds here, the IAM role handles it.
AWS_REGION=eu-central-1
BEDROCK_MODEL_ID=<your chosen model id>

# Qdrant Cloud
QDRANT_URL=https://<your-cluster>.cloud.qdrant.io
QDRANT_API_KEY=<from Qdrant Cloud dashboard>

# Google Cloud
GOOGLE_MAPS_API_KEY=<key restricted to your bundle id and these APIs>
GOOGLE_PLACES_API_KEY=<same or separate>
GOOGLE_ROUTES_API_KEY=<same or separate>

# App config
LOG_LEVEL=INFO
RATE_LIMIT_PER_USER_PER_MIN=30
ALLOWED_USER_IDS=<comma-separated participant codes — see §6>
EOF

chmod 600 .env.production   # owner-only readable
```

**Never commit this file.** Add `.env.production` to `.gitignore` if it isn't already. Commit a `.env.example` instead.

### 3.9 Deploy

```bash
# On the EC2 box:
git clone <your repo>
cd <repo>
# Place the .env.production from §3.8 here.
docker compose -f docker-compose.prod.yml up -d --build

# Watch the logs to confirm Caddy gets a cert:
docker compose -f docker-compose.prod.yml logs -f caddy
# You should see "obtained certificate" within a minute.

# Then hit the health endpoint from your laptop:
curl https://api.<your-domain>.com/healthz
```

If the health check returns 200, you're live.

---

## 4. Backend changes needed for cloud deployment

These are code changes, not deployment steps. They go in the `ops/cloud-deployment` branch.

### 4.1 Health endpoint

`GET /healthz` returns 200 with `{"status": "ok", "version": "<git-sha>"}`. Caddy's logs and any uptime monitor will hit this.

### 4.2 Per-user rate limit

Use `slowapi` (FastAPI-compatible). Limit by `user_id` from the request body, not IP — multiple participants might be on the same school WiFi.

```python
# active/middleware/rate_limit.py
from slowapi import Limiter
from slowapi.util import get_remote_address

def user_id_from_request(request):
    # Read user_id from the JSON body or from a header, whichever convention you use.
    return request.headers.get("X-User-Id") or "anonymous"

limiter = Limiter(key_func=user_id_from_request, default_limits=["30/minute"])
```

The 30/min cap is generous for a real walk and ruinous to a runaway loop. Tune as needed.

### 4.3 Allow-list for participants

A simple gate that rejects requests from unknown user_ids. Keeps casual scanners off the API and bounds Bedrock spend.

```python
# active/middleware/allowlist.py
from fastapi import HTTPException, Request

ALLOWED = set(os.environ["ALLOWED_USER_IDS"].split(","))

async def require_allowed_user(request: Request):
    uid = request.headers.get("X-User-Id")
    if not uid or uid not in ALLOWED:
        raise HTTPException(403, "user not in study")
```

Mount as a dependency on every protected route. The participant's `user_id` is provisioned out-of-band and entered once when the app first launches (see §6).

### 4.4 Structured logs

Use `structlog` or stdlib `logging` with a JSON formatter. Every log line includes `user_id`, `request_id`, `endpoint`, `duration_ms`. Do not log request bodies in full — they contain user voice transcriptions and locations. Log a summary instead.

### 4.5 CORS

Restrict to the known origins (your domain, plus `localhost` for development). Don't ship `allow_origins=["*"]` to the user study.

---

## 5. Google API key hygiene

Treat these like cash. The keys end up in `.env.production` on the EC2 box, but they should be:

- **Restricted by API.** A Maps key cannot call Routes. A Routes key cannot call Places. Separate keys per API.
- **Restricted by referrer / IP.** In Google Cloud Console → Credentials → restrict the key. Server-side keys should be IP-locked to the EC2 elastic IP. Client-side keys (used in the Flutter app, e.g. for the in-app Maps SDK) restrict by Android package name + SHA-1, and iOS bundle ID.
- **Quota-capped.** Set a daily quota limit on each API. If something goes wrong, the cap stops the bleeding.
- **Budgeted.** Cloud Console → Billing → Budgets → set a $50/mo alarm at 50%, 90%, 100%. Email yourself.

The same applies to the Qdrant Cloud API key — though it has less cost downside, it still grants full control of your collections.

---

## 6. Participant identity (the user study auth)

Simplest design that holds up:

1. Before the study, generate `N` random codes (e.g. `ACTV-7K3M-XQ`). Add them to `ALLOWED_USER_IDS` in `.env.production`.
2. Hand a unique code to each participant during consent.
3. The Flutter app's first-launch screen asks for the code. The app stores it in secure storage (Keychain on iOS, EncryptedSharedPreferences on Android).
4. Every backend request sends `X-User-Id: <code>` header. The middleware in §4.3 enforces the allow-list.

No passwords. No accounts. No PII on the device beyond what the participant chooses to say to the app. If a code leaks, you rotate that one and replace the participant's code.

For the Qdrant memory partitioning, use the code as the partition key (Qdrant payload filter on `user_id`). One namespace per participant; on study end, you can purge by filter.

---

## 7. Logging, monitoring, observability

For v1, "observability" means three things:

1. **Caddy access logs** — `/data/var/log/caddy/access.log` inside the container, mounted to the host. Tail this during the study.
2. **Backend logs** — `docker compose logs backend --since 1h`. Set up `journalctl` rotation.
3. **AWS CloudWatch alarms.**
   - Bedrock invocation count > expected → email.
   - EC2 CPU > 80% for 10 min → email.
   - EC2 status check failed → email.

You don't need Datadog, Grafana, or Prometheus for a study with tens of users. You'll know if the box is sick — your phone will tell you.

If a more serious post-study analysis is needed, ship the JSON logs to a free-tier service (Better Stack, Logtail, etc.) at the end of the study. Don't try to integrate that during the study.

---

## 8. Backup & disaster recovery (right-sized for v1)

- **Qdrant Cloud** does its own backups. Trust them.
- **EC2 root volume**: take an AMI snapshot once at the start of the study and once at the end. That's it.
- **Logs**: at the end of the study, `scp` them off the box to a local archive before tearing the instance down.
- **Code**: lives in git. The deploy command is `git pull && docker compose -f docker-compose.prod.yml up -d --build`. You can re-deploy from scratch in 10 minutes if the box is lost.

If something melts at 11 PM during the study: you are **not** rolling back; you are restarting the container. `docker compose restart backend` fixes 80% of issues. The runbook covers the rest.

---

## 9. Tearing it down after the study

When the study ends:

1. Export Qdrant collections (Cloud dashboard → Snapshot → download).
2. `scp` the Caddy access log and backend logs off the box.
3. Stop the EC2 instance (don't terminate yet — keep the elastic IP attached for a week in case you need to bring it back).
4. After two weeks of quiet, terminate the instance, release the elastic IP, delete the Qdrant Cloud cluster.
5. Cancel the Bedrock model access if you don't need it for next phase.
6. Document the final cost. Useful for the next user study.

---

## 10. What changes when you outgrow this setup

You're past v1 when any of these become true:

- More than ~50 concurrent users.
- Multiple deploys per day.
- Multiple developers needing isolated staging environments.
- A real product launch (not a study).

At that point, the natural upgrade path is: ECS Fargate behind an Application Load Balancer, container images in ECR, secrets in Parameter Store, infra in Terraform. None of which v1 needs.
