#!/usr/bin/env bash
# Run on the EC2 box from any directory — navigates to repo root automatically.
set -euo pipefail

cd "$(dirname "$0")/.."

git pull
docker compose -f docker-compose.prod.yml up -d --build
docker compose -f docker-compose.prod.yml ps
