#!/bin/sh
set -e

# Generate a cryptographically random JWT_SECRET at container startup if not
# provided externally. This prevents the hardcoded default from being used in
# production while keeping zero .env files in version control.
DEFAULT_SECRET="meridianops-local-secret-key-change-in-production"
if [ -z "$JWT_SECRET" ] || [ "$JWT_SECRET" = "$DEFAULT_SECRET" ]; then
  JWT_SECRET=$(cat /dev/urandom | od -An -tx1 | tr -d ' \n' | head -c 96)
  export JWT_SECRET
  echo "[entrypoint] JWT_SECRET generated (not externally provided)"
fi

# Ensure the data directory exists when running with a file-based DB.
if [ -n "$DB_PATH" ] && [ "$DB_PATH" != ":memory:" ]; then
  mkdir -p "$(dirname "$DB_PATH")"
fi

exec "$@"
