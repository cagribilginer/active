# Deployment Tasks — For the Ops Branch

> Branch: `ops/cloud-deployment`. Work through these in order. Each task has an acceptance criterion. **Don't open the next one until the current one passes.**
>
> Reference for technical details: `SPEC.md`. When prompting Claude Code: `"Implement D2.3 from docs/ops/TASKS.md. Read SPEC.md §3.6 first. Plan first, then code."`

---

## Phase A — Tunnel for development (do this first, today)

### D0.1 — Cloudflare Tunnel running locally
- Install `cloudflared` (`brew install cloudflared`).
- Start the existing dev backend (`docker compose up -d`).
- Start the tunnel (`cloudflared tunnel --url http://localhost:8000`).
- Note the trycloudflare URL.

**Done when** `curl https://<the-trycloudflare-url>/healthz` from a phone hotspot returns 200.

### D0.2 — Flutter `BACKEND_URL` env var
- Add `lib/config/env.dart` per `SPEC.md` §2.
- Replace every hardcoded `http://192.168.*` or `http://localhost` with `Env.backendUrl`.
- Update the build/run commands in the README to show `--dart-define=BACKEND_URL=...`.

**Done when** `git grep -nE 'http://(192\.168|localhost)'` in the Flutter project returns only docs / comments. The app launches and reaches the backend through the tunnel from cellular.

### D0.3 — Drop ATS exceptions from `Info.plist`
- The local-IP HTTP exceptions in `Info.plist` are no longer needed (Cloudflare gives us HTTPS).
- Remove the `NSAppTransportSecurity` exception entries. **Leave** any keys for hardware permissions (camera, microphone, location) untouched.
- Per master-rules: do not edit `AndroidManifest.xml` while doing this.

**Done when** the `Info.plist` diff shows only ATS exception removals, the app still builds for iOS, and a release build can reach the tunneled backend.

---

## Phase B — Cloud deployment (do this ~1 week before the user study)

### D1 — Account & domain setup

#### D1.1 — AWS account decision
- Confirm with the team: which AWS account? (Per `ROADMAP.md`, decision point 2.)
- Create or use the chosen account. Add a billing alarm at $50/mo.
- Pick the AWS region. **Verify the chosen Bedrock model is enabled in that region** before proceeding.

**Done when** you can log in to the AWS console in the chosen region and see Bedrock listed under "Model access" with the project's chosen model showing "Access granted."

#### D1.2 — Domain
- Register a domain (or pick a free subdomain provider per the team decision).
- Cost: ~$10/yr for a real domain.

**Done when** you own a domain whose DNS records you can edit.

#### D1.3 — Qdrant Cloud cluster
- Sign up at cloud.qdrant.io (no credit card needed for free tier).
- Create a free-tier cluster in a region geographically close to the EC2 region you'll pick.
- Save the cluster URL and API key.

**Done when** `curl -H "api-key: $KEY" https://<cluster>.cloud.qdrant.io/collections` returns 200.

### D2 — EC2 provisioning

#### D2.1 — IAM role for Bedrock
- Create role `active-backend-role`, trusted entity `EC2`, attach `AmazonBedrockFullAccess` policy.
- Add a tightening note to a `infra/iam-todo.md` file: before the study, replace `AmazonBedrockFullAccess` with a custom least-privilege policy (specific model ARNs and operations only).

**Done when** the role exists in the IAM console and `infra/iam-todo.md` is committed with the tightening reminder.

#### D2.2 — Launch the EC2 instance
- Per `SPEC.md` §3.2: t3.medium, Ubuntu 22.04 LTS, 20 GB gp3, security group with SSH/80/443, new key pair.
- Allocate an Elastic IP and attach it.
- Attach the IAM role from D2.1.

**Done when** you can SSH in, and `aws sts get-caller-identity` on the instance shows the role's ARN (not a user ARN).

#### D2.3 — DNS A record
- Add `api.<your-domain>` → Elastic IP.

**Done when** `dig api.<your-domain>` returns the elastic IP. Allow up to 30 min for propagation.

#### D2.4 — Install Docker + Compose plugin
- Per `SPEC.md` §3.5.

**Done when** `docker run --rm hello-world` succeeds without sudo as the `ubuntu` user (you may need to log out/in once for group membership).

### D3 — Backend changes (in code, on the `ops/cloud-deployment` branch)

> These changes don't break local dev — they add new files / endpoints, gated by config.

#### D3.1 — `/healthz` endpoint
- Add to the existing FastAPI app. Returns `{"status": "ok", "version": <git sha>}`.

**Done when** `pytest tests/test_health.py::test_healthz_returns_ok` passes and `curl localhost:8000/healthz` works locally.

#### D3.2 — Per-user rate limiter
- Add `slowapi` to dependencies.
- Implement `active/middleware/rate_limit.py` per `SPEC.md` §4.2.
- Mount on the agent-handling routes (not on `/healthz`).

**Done when** a test posts the same `X-User-Id` 31 times in a minute and the 31st returns 429.

#### D3.3 — Allow-list middleware
- Implement `active/middleware/allowlist.py` per `SPEC.md` §4.3.
- If `ALLOWED_USER_IDS` env var is unset, allow all (so dev still works).
- If set, enforce.

**Done when** test with `ALLOWED_USER_IDS="abc,def"` accepts `X-User-Id: abc`, rejects `X-User-Id: xyz` with 403, and a missing header rejects with 403.

#### D3.4 — Structured JSON logging
- Configure logger to emit JSON with `user_id`, `request_id`, `endpoint`, `duration_ms`.
- Tag policy unchanged: per master-rules, semantic tags like `[ROUTER]`, `[MONITOR]` etc. still appear in the message field.
- Ensure no full request bodies are logged.

**Done when** `docker compose logs backend` produces parseable JSON lines with the listed fields.

#### D3.5 — CORS lockdown
- Set `allow_origins` to `[Env.backendDomain, "http://localhost:*"]` style.
- Default permissive in dev, strict in prod (gate on env var).

**Done when** a curl from a forbidden origin gets a CORS error in the response headers.

#### D3.6 — `.env.example` at repo root
- List every env var the backend reads. No real values — just keys and a comment per var.
- This is the ONE file both branches will append to. Rule: only add lines, never edit existing ones, to minimize merge conflicts with the monitor-agent branch.

**Done when** `.env.example` is committed and `grep -E '^[A-Z_]+=' .env.example` lists every var that the code reads via `os.environ`.

### D4 — Production compose & Caddy

#### D4.1 — `docker-compose.prod.yml`
- Per `SPEC.md` §3.6. Two services: backend, caddy.
- Backend has no published `ports` — only `expose`.
- Named volumes for caddy data/config.

**Done when** `docker compose -f docker-compose.prod.yml config` validates with no errors.

#### D4.2 — `Caddyfile`
- Per `SPEC.md` §3.7. One site block. Reverse proxy to `backend:8000`. Access logs to a mounted volume.

**Done when** the file is committed at repo root.

#### D4.3 — `.env.production` template
- A second template file, `.env.production.example`, with the production-specific keys (e.g. `ALLOWED_USER_IDS`, `RATE_LIMIT_PER_USER_PER_MIN`).
- Document in the file's header comment that the real `.env.production` lives only on the EC2 box and is never committed.
- Add `.env.production` to `.gitignore`.

**Done when** `.gitignore` includes `.env.production` and the example file is committed.

#### D4.4 — Deploy script
- `infra/deploy.sh` — a tiny script that runs on the EC2 box and pulls/builds/restarts:
  ```bash
  #!/usr/bin/env bash
  set -euo pipefail
  cd /home/ubuntu/active
  git pull --ff-only
  docker compose -f docker-compose.prod.yml up -d --build
  docker compose -f docker-compose.prod.yml ps
  ```

**Done when** the script exists, is executable, and a dry-run on the EC2 box redeploys cleanly.

### D5 — First deploy

#### D5.1 — Bring up the stack
- SSH to EC2, clone the repo, populate `.env.production` with real values per `SPEC.md` §3.8.
- Run `docker compose -f docker-compose.prod.yml up -d --build`.
- Watch `docker compose logs -f caddy` until Caddy logs `obtained certificate`.

**Done when** `curl https://api.<your-domain>/healthz` returns 200 from your laptop.

#### D5.2 — End-to-end smoke test
- Update the Flutter app's `BACKEND_URL` to the production domain.
- Build a release-mode app on a real phone.
- Run through one full user flow: launch → enter participant code → ask the agent something → get a response.

**Done when** the full flow works and you can see the corresponding log lines on the EC2 box.

### D6 — Pre-study hardening

#### D6.1 — Tighten the Bedrock IAM policy
- Replace `AmazonBedrockFullAccess` on `active-backend-role` with a custom policy that allows only `bedrock:InvokeModel` and `bedrock:InvokeModelWithResponseStream` on the specific model ARN you use.
- Re-deploy and verify Bedrock calls still work.
- Delete the `infra/iam-todo.md` reminder.

**Done when** the role's policy is custom and minimal, and a smoke test confirms the agent flow still works.

#### D6.2 — Restrict Google API keys
- In Google Cloud Console, create separate keys per API (Maps, Routes, Places, STT, TTS).
- Server-side keys: IP-restrict to the EC2 elastic IP.
- Client-side keys (Maps SDK in Flutter): restrict by app bundle id / SHA-1.
- Set a daily quota cap per API.
- Set a Cloud billing budget alarm.

**Done when** all keys show "API restrictions" + "Application restrictions" in the console. A request with the wrong restriction is rejected.

#### D6.3 — Populate `ALLOWED_USER_IDS`
- Generate participant codes (per `SPEC.md` §6).
- Update `.env.production` on the EC2 box.
- Restart the backend container.
- Print the codes for the consent meeting.

**Done when** `curl -H "X-User-Id: <a-real-code>" https://api.<domain>/some-protected-route` works and a fake code returns 403.

#### D6.4 — CloudWatch alarms
- Bedrock invocation count > expected daily ceiling → email.
- EC2 CPU > 80% for 10 min → email.
- EC2 status check failed → email.

**Done when** test alarms fire (briefly drop the CPU threshold to 1% to confirm).

#### D6.5 — Run the runbook drill
- With the rest of the team, walk through `RUNBOOK.md` end to end. Practice the "backend is down at 11 PM" recovery once. Update the runbook with anything that was unclear.

**Done when** the team can execute every runbook procedure from memory or doc, with no surprises.

---

## Coordinating with the monitor-agent branch

- Both branches will edit `.env.example`. Rule: append-only on this file. If both branches add a line, git's auto-merge handles it.
- If you (ops) need to change a backend route signature, ping the monitor-agent author first — there's overlap with `/monitor/*` routes.
- Merge order: ops → main first, then monitor-agent rebases. Easier than the reverse.
- If you find yourself touching `active/monitor/*`, stop and ask. That code belongs to the other branch.
