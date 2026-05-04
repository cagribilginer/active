#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# EC2 Smoke Test — runs against the live https://api.active-study.duckdns.org
#
# Usage:
#   chmod +x tests/smoke_test_ec2.sh
#   JWT=<supabase-bearer-token> bash tests/smoke_test_ec2.sh
#
# Set JWT via:
#   export JWT=$(curl -s -X POST \
#     "https://eehzbejlhwdesfdujfsz.supabase.co/auth/v1/token?grant_type=password" \
#     -H "apikey: YOUR_SUPABASE_ANON_KEY" \
#     -H "Content-Type: application/json" \
#     -d '{"email":"your@email.com","password":"yourpassword"}' | python3 -c "import sys,json; print(json.load(sys.stdin)['access_token'])")
# ---------------------------------------------------------------------------

set -uo pipefail

BASE_URL="https://api.active-study.duckdns.org"
JWT="${JWT:-}"
PASS=0
FAIL=0

# ── colours ──────────────────────────────────────────────────────────────────
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

pass() { echo -e "${GREEN}  ✓ $1${NC}"; PASS=$((PASS+1)); }
fail() { echo -e "${RED}  ✗ $1${NC}"; FAIL=$((FAIL+1)); }
header() { echo -e "\n${YELLOW}── $1 ──${NC}"; }

# ── auth header ──────────────────────────────────────────────────────────────
if [[ -z "$JWT" ]]; then
  echo -e "${RED}ERROR: JWT env var not set.${NC}"
  echo "Get one with:"
  echo "  export JWT=\$(curl -s -X POST \\"
  echo "    \"https://eehzbejlhwdesfdujfsz.supabase.co/auth/v1/token?grant_type=password\" \\"
  echo "    -H \"apikey: YOUR_ANON_KEY\" \\"
  echo "    -H \"Content-Type: application/json\" \\"
  echo "    -d '{\"email\":\"you@example.com\",\"password\":\"yourpassword\"}' \\"
  echo "    | python3 -c \"import sys,json; print(json.load(sys.stdin)['access_token'])\")"
  exit 1
fi

AUTH=(-H "Authorization: Bearer $JWT" -H "Content-Type: application/json")

# ── helper: POST and check status ────────────────────────────────────────────
check_status() {
  local label="$1"
  local url="$2"
  local body="$3"
  local expected_status="$4"
  local check_field="${5:-}"
  local check_value="${6:-}"

  response=$(curl -s -w "\n%{http_code}" -X POST "$url" "${AUTH[@]}" -d "$body")
  http_code=$(echo "$response" | tail -1)
  body_out=$(echo "$response" | head -n -1)

  if [[ "$http_code" != "$expected_status" ]]; then
    fail "$label — expected HTTP $expected_status, got $http_code: $body_out"
    return
  fi

  if [[ -n "$check_field" ]]; then
    actual=$(echo "$body_out" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('$check_field','MISSING'))" 2>/dev/null || echo "PARSE_ERROR")
    if [[ "$actual" == "$check_value" ]]; then
      pass "$label (HTTP $http_code, $check_field=$actual)"
    else
      fail "$label — $check_field expected '$check_value', got '$actual'"
    fi
  else
    pass "$label (HTTP $http_code)"
  fi
}

# ── 1. Health ─────────────────────────────────────────────────────────────────
header "1. Health check (no auth needed)"
response=$(curl -s -w "\n%{http_code}" "$BASE_URL/healthz")
http_code=$(echo "$response" | tail -1)
body_out=$(echo "$response" | head -n -1)
if [[ "$http_code" == "200" ]]; then
  pass "GET /healthz → $body_out"
else
  fail "GET /healthz → HTTP $http_code: $body_out"
fi

# ── 2. Main pipeline — ar_tap (informational mode) ───────────────────────────
header "2. POST /v1/process — ar_tap (Hagia Sophia)"
HAGIA_SOPHIA=$(cat "$(dirname "$0")/dummy_packets/istanbul_hagia_sophia.json")
check_status \
  "ar_tap Hagia Sophia" \
  "$BASE_URL/v1/process" \
  "$HAGIA_SOPHIA" \
  "200" \
  "mode" "informational"

# ── 3. Main pipeline — voice (companion mode) ────────────────────────────────
header "3. POST /v1/process — voice tired+hungry (companion mode)"
VOICE_TIRED=$(cat "$(dirname "$0")/dummy_packets/istanbul_voice_tired.json")
response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/v1/process" "${AUTH[@]}" -d "$VOICE_TIRED")
http_code=$(echo "$response" | tail -1)
body_out=$(echo "$response" | head -n -1)
if [[ "$http_code" == "200" ]]; then
  reply=$(echo "$body_out" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('reply_text','')[:80])" 2>/dev/null || echo "")
  if [[ -n "$reply" ]]; then
    pass "voice tired+hungry — reply: \"$reply...\""
  else
    fail "voice tired+hungry — HTTP 200 but reply_text empty or missing: $body_out"
  fi
else
  fail "voice tired+hungry — HTTP $http_code: $body_out"
fi

# ── 4. Main pipeline — voice find coffee (info/companion) ────────────────────
header "4. POST /v1/process — voice find coffee"
FIND_COFFEE=$(cat "$(dirname "$0")/dummy_packets/istanbul_sprint2_find_coffee.json")
response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/v1/process" "${AUTH[@]}" -d "$FIND_COFFEE")
http_code=$(echo "$response" | tail -1)
body_out=$(echo "$response" | head -n -1)
if [[ "$http_code" == "200" ]]; then
  reply=$(echo "$body_out" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('reply_text','')[:80])" 2>/dev/null || echo "")
  if [[ -n "$reply" ]]; then
    pass "find coffee — reply: \"$reply...\""
  else
    fail "find coffee — HTTP 200 but reply_text empty: $body_out"
  fi
else
  fail "find coffee — HTTP $http_code: $body_out"
fi

# ── 5. Monitor — check safe location ─────────────────────────────────────────
header "5. POST /v1/monitor/check-location — safe urban area"
check_status \
  "check-location safe" \
  "$BASE_URL/v1/monitor/check-location" \
  '{"location":[41.0086,28.9802],"context":{"route_type":"urban"}}' \
  "200"

# ── 6. Monitor — check location no context ───────────────────────────────────
header "6. POST /v1/monitor/check-location — empty context (defaults)"
check_status \
  "check-location empty context" \
  "$BASE_URL/v1/monitor/check-location" \
  '{"location":[41.0086,28.9802]}' \
  "200"

# ── 7. Monitor — evaluate two routes ─────────────────────────────────────────
header "7. POST /v1/monitor/evaluate-routes — two routes"
ROUTES='{
  "routes": [
    {
      "id": "route_urban",
      "origin": [41.0082, 28.9784],
      "destination": [41.0136, 28.9550],
      "geometry": [[41.0082, 28.9784], [41.0100, 28.9700], [41.0136, 28.9550]],
      "distance_meters": 2340,
      "duration_seconds": 1800,
      "type": "urban"
    },
    {
      "id": "route_rural",
      "origin": [41.0082, 28.9784],
      "destination": [41.0200, 28.9400],
      "geometry": [[41.0082, 28.9784], [41.0200, 28.9400]],
      "distance_meters": 5000,
      "duration_seconds": 3600,
      "type": "rural"
    }
  ]
}'
response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/v1/monitor/evaluate-routes" "${AUTH[@]}" -d "$ROUTES")
http_code=$(echo "$response" | tail -1)
body_out=$(echo "$response" | head -n -1)
if [[ "$http_code" == "200" ]]; then
  primary_id=$(echo "$body_out" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d['primary_route']['id'])" 2>/dev/null || echo "PARSE_ERROR")
  score=$(echo "$body_out" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d['primary_assessment']['safety_score'])" 2>/dev/null || echo "?")
  pass "evaluate-routes — primary=$primary_id score=$score"
else
  fail "evaluate-routes — HTTP $http_code: $body_out"
fi

# ── 8. Monitor — evaluate single route (no alternatives) ─────────────────────
header "8. POST /v1/monitor/evaluate-routes — single route"
response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/v1/monitor/evaluate-routes" "${AUTH[@]}" \
  -d '{"routes":[{"id":"only_route","origin":[41.0,28.9],"destination":[41.1,29.0],"geometry":[[41.0,28.9],[41.1,29.0]],"distance_meters":3000,"duration_seconds":2000,"type":"mixed"}]}')
http_code=$(echo "$response" | tail -1)
body_out=$(echo "$response" | head -n -1)
if [[ "$http_code" == "200" ]]; then
  alts=$(echo "$body_out" | python3 -c "import sys,json; d=json.load(sys.stdin); print(len(d['alternatives']))" 2>/dev/null || echo "?")
  if [[ "$alts" == "0" ]]; then
    pass "single route — alternatives=0 as expected"
  else
    fail "single route — expected alternatives=0, got $alts"
  fi
else
  fail "single route — HTTP $http_code: $body_out"
fi

# ── 9. Validation — missing required field ───────────────────────────────────
header "9. Validation — missing location field → 422"
check_status \
  "missing location → 422" \
  "$BASE_URL/v1/monitor/check-location" \
  '{"context":{"route_type":"urban"}}' \
  "422"

# ── 10. Auth — no token → 401 ────────────────────────────────────────────────
header "10. Auth — no token → 401"
response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/v1/process" \
  -H "Content-Type: application/json" -d "$HAGIA_SOPHIA")
http_code=$(echo "$response" | tail -1)
if [[ "$http_code" == "401" ]]; then
  pass "no token → 401"
else
  fail "no token — expected 401, got $http_code"
fi

# ── Summary ───────────────────────────────────────────────────────────────────
echo -e "\n────────────────────────────────────────"
TOTAL=$((PASS + FAIL))
if [[ $FAIL -eq 0 ]]; then
  echo -e "${GREEN}All $TOTAL tests passed.${NC}"
else
  echo -e "${RED}$FAIL/$TOTAL tests FAILED.${NC}"
  exit 1
fi
