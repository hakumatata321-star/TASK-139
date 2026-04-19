#!/usr/bin/env bash
set -e

echo "=== MeridianOps Test Suite ==="
echo ""

# ── macOS guard ───────────────────────────────────────────────────────────────
if [ "$(uname)" != "Darwin" ]; then
  echo "INFO: This is an iOS/macOS-only project."
  echo "      Detected OS: $(uname -s)"
  echo "      Tests require a macOS environment and are skipped on other platforms."
  echo "      No Docker, no test runner executed."
  exit 0
fi
echo "OS check passed: macOS $(sw_vers -productVersion)"
echo ""

# Build all Docker services and verify frontend image
echo "[1/5] Building Docker services (server + frontend)..."
docker compose build --progress=plain
docker build --progress=plain -t meridianops-frontend ./ui

echo ""
echo "[2/5] Starting server..."
docker compose up -d

echo ""
echo "[3/5] Waiting for server to be healthy..."
MAX_WAIT=90
ELAPSED=0
until curl -sf http://localhost:3001/health > /dev/null 2>&1; do
  if [ $ELAPSED -ge $MAX_WAIT ]; then
    echo "ERROR: Server failed to become healthy within ${MAX_WAIT}s"
    docker compose logs server
    docker compose down --remove-orphans
    exit 1
  fi
  sleep 3
  ELAPSED=$((ELAPSED + 3))
done
echo "Server is healthy at http://localhost:3001"

echo ""
echo "[4/5] Running tests in Docker container..."
docker build --progress=plain --target tester -t meridianops-tester ./server
docker run --rm \
  -e NODE_ENV=test \
  -e DB_PATH=":memory:" \
  meridianops-tester
TEST_EXIT=$?

echo ""
echo "[5/5] Cleaning up..."
docker compose down --remove-orphans

if [ $TEST_EXIT -eq 0 ]; then
  echo ""
  echo "All tests passed!"
else
  echo ""
  echo "Tests failed with exit code $TEST_EXIT"
  exit $TEST_EXIT
fi
