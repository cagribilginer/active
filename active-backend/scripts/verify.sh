#!/bin/bash
set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

pass() { echo -e "${GREEN}✓ $1${NC}"; }
fail() { echo -e "${RED}✗ $1${NC}"; exit 1; }
warn() { echo -e "${YELLOW}⚠ $1${NC}"; }

echo "═══════════════════════════════════════"
echo "  A.C.T.I.V.E. Verification Protocol"
echo "═══════════════════════════════════════"
echo ""

# Step 1: Syntax
echo "Step 1: Syntax check..."
find app/ -name "*.py" -exec python -m py_compile {} \; 2>&1 && pass "All files compile" || fail "Syntax errors found"

# Step 2: Type hints on functions
echo ""
echo "Step 2: Type hint coverage..."
MISSING=$(grep -rn "def " app/ --include="*.py" | grep -v "-> " | grep -v "__init__" | grep -v "# type:" | wc -l)
if [ "$MISSING" -gt 0 ]; then
    warn "$MISSING functions missing return type hints:"
    grep -rn "def " app/ --include="*.py" | grep -v "-> " | grep -v "__init__" | grep -v "# type:" | head -10
else
    pass "All functions have return type hints"
fi

# Step 3: Import structure
echo ""
echo "Step 3: Import structure..."
VIOLATIONS=0
grep -rqn "from app.api" app/tools/ 2>/dev/null && warn "tools/ imports from api/" && VIOLATIONS=$((VIOLATIONS+1))
grep -rqn "from app.agent" app/models/ 2>/dev/null && warn "models/ imports from agent/" && VIOLATIONS=$((VIOLATIONS+1))
grep -rqn "from app.tools" app/models/ 2>/dev/null && warn "models/ imports from tools/" && VIOLATIONS=$((VIOLATIONS+1))
grep -rqn "from app.api" app/agent/ 2>/dev/null && warn "agent/ imports from api/" && VIOLATIONS=$((VIOLATIONS+1))
[ "$VIOLATIONS" -eq 0 ] && pass "No cross-layer imports" || fail "$VIOLATIONS import violations"

# Step 4: No hardcoded secrets
echo ""
echo "Step 4: Secret scan..."
SECRETS=0
grep -rqn "AIza" app/ tests/ --include="*.py" 2>/dev/null && warn "Possible Google API key found" && SECRETS=$((SECRETS+1))
grep -rqn "sk-" app/ tests/ --include="*.py" 2>/dev/null && warn "Possible secret key found" && SECRETS=$((SECRETS+1))
[ "$SECRETS" -eq 0 ] && pass "No hardcoded secrets" || fail "Possible secrets found"

# Step 5: No blocking I/O
echo ""
echo "Step 5: Blocking I/O check..."
BLOCKING=0
grep -rqn "import requests" app/ --include="*.py" 2>/dev/null && warn "Found 'import requests' — use httpx" && BLOCKING=$((BLOCKING+1))
grep -rqn "time\.sleep" app/ --include="*.py" 2>/dev/null && warn "Found time.sleep — no blocking sleep" && BLOCKING=$((BLOCKING+1))
[ "$BLOCKING" -eq 0 ] && pass "No blocking I/O" || fail "Blocking I/O found"

# Step 6: No prints
echo ""
echo "Step 6: Print statement check..."
PRINTS=$(grep -rn "print(" app/ --include="*.py" 2>/dev/null | grep -v "# debug" | wc -l)
[ "$PRINTS" -eq 0 ] && pass "No print statements" || warn "$PRINTS print statements found — use logger"

# Step 7: Tests
echo ""
echo "Step 7: Running tests..."
if [ -d "tests" ] && [ "$(find tests/ -name 'test_*.py' | wc -l)" -gt 0 ]; then
    python -m pytest tests/ -v --tb=short 2>&1
    [ $? -eq 0 ] && pass "All tests pass" || fail "Tests failed"
else
    warn "No test files found yet — expected for early prompts"
fi

# Step 8: Server boot (only if main.py has the app wired)
echo ""
echo "Step 8: Server boot check..."
if grep -q "include_router" app/main.py 2>/dev/null; then
    python -c "
from fastapi.testclient import TestClient
try:
    from app.main import app
    client = TestClient(app)
    r = client.get('/v1/health')
    assert r.status_code == 200, f'Status {r.status_code}'
    print('Server boots and health check passes')
except Exception as e:
    print(f'Server boot failed: {e}')
    exit(1)
" 2>&1
    [ $? -eq 0 ] && pass "Server starts" || fail "Server won't boot"
else
    warn "App not fully wired yet — skipping server boot"
fi

echo ""
echo "═══════════════════════════════════════"
echo "  Verification complete"
echo "═══════════════════════════════════════"
