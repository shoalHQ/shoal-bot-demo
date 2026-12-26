#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CMD="${1:-start}"

case "$CMD" in
  start)
    cd "$ROOT_DIR/backend"
    exec bun src/server.ts
    ;;
  dev)
    cd "$ROOT_DIR/backend"
    exec bun --watch src/server.ts
    ;;
  test)
    cd "$ROOT_DIR/backend"
    exec bun test
    ;;
  *)
    echo "Usage: $0 {start|dev|test}" >&2
    exit 1
    ;;
esac
