# TESTING.md — Verification Protocol

> After every prompt in IMPLEMENTATION.md, Claude Code must run this verification checklist before reporting "done."
> This file is referenced in CLAUDE.md as a project rule. The coding agent must never skip verification.

---

## The Rule

**Every prompt ends with verification. No exceptions.**

After completing any prompt from IMPLEMENTATION.md, run the full verification sequence below before saying you're done. If any step fails, fix it and re-run. Do not move on to the next prompt until all checks pass.

---

## Verification Sequence

Run these in order. Stop at the first failure, fix it, then restart the sequence.

### Step 1 — Syntax Check

```bash
python -m py_compile app/**/*.py 2>&1 | head -20
```

If any file fails to compile, fix the syntax error immediately.

Quick alternative — just try to import the main app:

```bash
python -c "from app.main import app" 2>&1
```

If this fails after Prompt 11+, something is broken in the wiring.

### Step 2 — Type Check (lightweight)

```bash
pip install pyright --break-system-packages 2>/dev/null
pyright app/ --level basic 2>&1 | tail -20
```

We're not aiming for zero errors on day one, but watch for:
- Missing return types on public functions → fix immediately
- `Any` leaking into function signatures → add proper types
- Import errors → something is miswired

If pyright is too noisy early on, at minimum run:

```bash
grep -rn "def " app/ | grep -v "-> " | grep -v "__init__" | grep -v "# type:"
```

Every function (except `__init__`) must have a return type annotation. Fix any that don't.

### Step 3 — Import Structure Validation

```bash
echo "=== Checking for cross-layer imports ==="

# tools/ must not import from api/
grep -rn "from app.api" app/tools/ && echo "FAIL: tools imports from api" && exit 1

# models/ must not import from agent/ or tools/
grep -rn "from app.agent" app/models/ && echo "FAIL: models imports from agent" && exit 1
grep -rn "from app.tools" app/models/ && echo "FAIL: models imports from tools" && exit 1

# agent/ must not import from api/
grep -rn "from app.api" app/agent/ && echo "FAIL: agent imports from api" && exit 1

echo "PASS: No cross-layer imports"
```

### Step 4 — No Hardcoded Secrets

```bash
echo "=== Checking for hardcoded secrets ==="

# Look for common patterns
grep -rn "AIza" app/ tests/ --include="*.py" && echo "FAIL: Possible Google API key" && exit 1
grep -rn "sk-" app/ tests/ --include="*.py" && echo "FAIL: Possible secret key" && exit 1
grep -rn "eyJ" app/ tests/ --include="*.py" | grep -v "test_" && echo "FAIL: Possible JWT token" && exit 1
grep -rn "password\s*=" app/ --include="*.py" | grep -v "config" | grep -v "#" && echo "WARN: Check these lines"

echo "PASS: No obvious hardcoded secrets"
```

### Step 5 — No Blocking I/O

```bash
echo "=== Checking for blocking I/O ==="

grep -rn "import requests" app/ --include="*.py" && echo "FAIL: Use httpx, not requests" && exit 1
grep -rn "time\.sleep" app/ --include="*.py" && echo "FAIL: No blocking sleep in async code" && exit 1
grep -rn "from requests" app/ --include="*.py" && echo "FAIL: Use httpx, not requests" && exit 1

echo "PASS: No blocking I/O"
```

### Step 6 — No Print Statements

```bash
echo "=== Checking for print statements ==="

grep -rn "print(" app/ --include="*.py" | grep -v "# debug" | grep -v "logger"
if [ $? -eq 0 ]; then
    echo "FAIL: Use logger from app/utils/logging.py, not print()"
    exit 1
fi

echo "PASS: No print statements in app/"
```

### Step 7 — Run Tests

```bash
python -m pytest tests/ -v --tb=short 2>&1
```

**All tests must pass.** If a test fails:
1. Read the error message
2. Determine if the bug is in the test or the implementation
3. Fix whichever is wrong
4. Re-run the full test suite (not just the fixed test)

### Step 8 — Test Coverage Check (Prompts that introduce tests)

For prompts that explicitly create test files, verify the tests actually test something meaningful:

```bash
python -m pytest tests/ -v --tb=short 2>&1 | grep -E "(PASSED|FAILED|ERROR)"
```

Check:
- Are there at least as many test functions as specified in the prompt?
- Do tests cover both happy path and error cases?
- Are assertions specific (not just `assert response is not None`)?

### Step 9 — Server Starts (Prompt 11+)

After the app is wired together (Prompt 11 onward), verify the server boots:

```bash
timeout 5 python -c "
import asyncio
from app.main import app
from fastapi.testclient import TestClient
client = TestClient(app)
r = client.get('/v1/health')
print(f'Health check: {r.status_code} {r.json()}')
assert r.status_code == 200, f'Health check failed: {r.status_code}'
print('PASS: Server starts and health check passes')
"
```

---

## Consolidated Verify Script

Save this as `scripts/verify.sh` and run it after every prompt:

```bash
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
```

---

## How to Use This With Claude Code

Add this to the bottom of every prompt you give to Claude Code:

```
When you're done, run `bash scripts/verify.sh` and show me the output.
If any step fails, fix the issue and re-run until all steps pass.
Do not tell me you're done until verify.sh passes completely.
```

Or, if you want Claude Code to internalize this permanently, add this line to your `CLAUDE.md`:

```
## Verification
After completing any task, run `bash scripts/verify.sh`. Fix all failures before reporting done. See TESTING.md for details.
```

---

## Test Writing Rules

When any prompt in IMPLEMENTATION.md says "Write tests," follow these rules:

### What Makes a Good Test

1. **Test behavior, not implementation.** Test "places tool returns cached data on second call" — not "redis.get was called once."
2. **One assertion per concept.** A test function can have multiple `assert` statements, but they should all validate the same logical behavior.
3. **Name tests as sentences.** `test_context_rules_returns_high_fatigue_for_10k_steps` — not `test_context_rules_1`.
4. **Always test the error path.** If a function can fail (API timeout, bad input, missing data), there must be a test for that failure.
5. **Use fixtures, not setup duplication.** Shared test data goes in `conftest.py`, not copy-pasted into each test file.

### What to Mock

| Layer | Mock it? | Why |
|---|---|---|
| Gemini API | Always | Costs tokens, non-deterministic, slow |
| Google Places API | Always | Costs money, rate limited |
| Supabase | Always in unit tests | External dependency |
| Redis | Always in unit tests | External dependency |
| Context rules tool | Never | Pure logic, no I/O — test the real thing |
| Mode classifier | Never | Pure logic — test the real thing |
| TTS cleaning | Never | Pure string manipulation — test the real thing |

### Minimum Test Counts Per Module

| Module | Minimum tests | Must cover |
|---|---|---|
| context_packet.py | 4 | Valid parse, invalid field, optional missing, extra fields |
| agent_response.py | 2 | Serialization round-trip, missing optional fields |
| mode_classifier.py | 10 | Every rule in the chain + default case |
| context_rules.py | 5 | Each signal dimension + missing data |
| places.py | 4 | Cache hit, cache miss, API error, malformed ID |
| user_profile.py | 4 | Get existing, get default, update merge, new user create |
| runner.py | 4 | TTS cleaning, overlay extraction, tool dispatch, no-tools case |
| routes.py | 4 | AR tap flow, voice flow, invalid payload, health check |
| prompts.py | 3 | Informational prompt build, companion prompt build, context dict assembly |

---

## Prompt Suffix Template

Copy this and paste it at the end of every IMPLEMENTATION.md prompt:

```
After completing this prompt:
1. Run: bash scripts/verify.sh
2. If any check fails, fix it and re-run
3. Show me the final verify.sh output
4. If this prompt included test writing, also show me: python -m pytest tests/ -v --tb=short
5. Do not proceed to the next prompt until all checks are green
```
