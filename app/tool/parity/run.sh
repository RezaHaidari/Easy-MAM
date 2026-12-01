#!/usr/bin/env bash
# Screen parity, start to end: the web app and the mock MAM API, the web shoot (Playwright),
# the app shoot (integration_test on macOS), then the diff and parity/report.html.
#
#   tool/parity/run.sh                 everything
#   tool/parity/run.sh --web           only the web shoot (then the diff)
#   tool/parity/run.sh --app           only the app shoot (then the diff)
#   tool/parity/run.sh --diff          only the diff of what is there
#
# Environment (see README.md): WEB_DIR (the web checkout holding tests/visual/parity.spec.ts),
# PARITY_WEB_PORT / PARITY_MOCK_PORT (5185 / 5186), PARITY_ONLY, PARITY_VIEWPORTS, PARITY_THEMES
# (comma-separated names; a filtered run keeps the other screens' pictures), PARITY_OPEN=1 opens
# the report.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd "$HERE/../.." && pwd)"
PARITY_DIR="$APP_DIR/parity"
WEB_DIR="${WEB_DIR:-$HOME/projects/easy-mam-web-interface-2/.claude/worktrees/v4-ui-new-api}"
WEB_PORT="${PARITY_WEB_PORT:-5185}"
MOCK_PORT="${PARITY_MOCK_PORT:-5186}"
export PARITY_ONLY="${PARITY_ONLY:-}" PARITY_VIEWPORTS="${PARITY_VIEWPORTS:-}" PARITY_THEMES="${PARITY_THEMES:-}"

do_web=1 do_app=1
case "${1:-}" in
  --web) do_app=0 ;;
  --app) do_web=0 ;;
  --diff) do_web=0 do_app=0 ;;
  "") ;;
  *) echo "usage: $0 [--web|--app|--diff]" >&2; exit 2 ;;
esac

say() { printf '\n\033[1mparity:\033[0m %s\n' "$*"; }
up() { curl -fsS -o /dev/null --max-time 5 "$1" 2>/dev/null; }

# A full run starts clean; a filtered one replaces only its own pictures.
if [[ -z "$PARITY_ONLY$PARITY_VIEWPORTS$PARITY_THEMES" ]]; then
  [[ $do_web == 1 ]] && rm -rf "$PARITY_DIR/web"
  [[ $do_app == 1 ]] && rm -rf "$PARITY_DIR/app"
  [[ $do_web == 1 || $do_app == 1 ]] && rm -rf "$PARITY_DIR/diff"
fi
mkdir -p "$PARITY_DIR/logs"

server_pid=""
cleanup() { [[ -n "$server_pid" ]] && kill "$server_pid" 2>/dev/null || true; }
trap cleanup EXIT INT TERM

if [[ $do_web == 1 || $do_app == 1 ]]; then
  if [[ ! -f "$WEB_DIR/scripts/mock-mam.mjs" ]]; then
    echo "WEB_DIR=$WEB_DIR is not the web checkout (no scripts/mock-mam.mjs)." >&2; exit 1
  fi
  if up "http://localhost:$MOCK_PORT/config.json" && { [[ $do_web == 0 ]] || up "http://localhost:$WEB_PORT/"; }; then
    say "reusing the web app on :$WEB_PORT and the mock on :$MOCK_PORT"
  else
    [[ -d "$WEB_DIR/node_modules" ]] || { echo "No node_modules in $WEB_DIR: run npm install there." >&2; exit 1; }
    say "starting the web app (:$WEB_PORT) and the mock API (:$MOCK_PORT) from $WEB_DIR"
    (cd "$WEB_DIR" && PORT="$WEB_PORT" MOCK_MAM_PORT="$MOCK_PORT" MOCK_MAM_MODE=Cloud exec node scripts/dev-mock.mjs) \
      >"$PARITY_DIR/logs/web-server.log" 2>&1 &
    server_pid=$!
    for _ in $(seq 1 180); do
      up "http://localhost:$MOCK_PORT/config.json" && up "http://localhost:$WEB_PORT/" && break
      kill -0 "$server_pid" 2>/dev/null || { echo "The web app stopped, see $PARITY_DIR/logs/web-server.log" >&2; exit 1; }
      sleep 1
    done
    up "http://localhost:$WEB_PORT/" || { echo "The web app did not start, see $PARITY_DIR/logs/web-server.log" >&2; exit 1; }
  fi
fi

# One instant for both shoots (the web's fixed clock).
export PARITY_NOW="$(node -e 'console.log(Date.now())')"

if [[ $do_web == 1 ]]; then
  if [[ ! -f "$WEB_DIR/tests/visual/parity.spec.ts" ]]; then
    echo "No tests/visual/parity.spec.ts in $WEB_DIR: merge the web branch parity-harness there, or set WEB_DIR." >&2
    exit 1
  fi
  say "web shoot (Playwright)"
  (cd "$WEB_DIR" && PARITY_DIR="$PARITY_DIR" PARITY_WEB_PORT="$WEB_PORT" PARITY_MOCK_PORT="$MOCK_PORT" \
    npx playwright test -c playwright.parity.config.ts) || say "the web shoot reported failures (continuing)"
fi

if [[ $do_app == 1 ]]; then
  # The macOS build bundles the native core; a worktree without it borrows the main checkout's.
  libs="$APP_DIR/../packages/emai_engine/macos/Libraries"
  if ! ls "$libs"/*.dylib >/dev/null 2>&1; then
    main="$(git -C "$APP_DIR" worktree list --porcelain | awk 'NR==1 {print $2}')"
    if ls "$main/packages/emai_engine/macos/Libraries"/*.dylib >/dev/null 2>&1; then
      say "copying the native core from $main"
      cp -c "$main/packages/emai_engine/macos/Libraries"/*.dylib "$libs/" 2>/dev/null || cp "$main/packages/emai_engine/macos/Libraries"/*.dylib "$libs/"
    else
      echo "The emai core is not built: run scripts/build_core.sh macos first." >&2; exit 1
    fi
  fi
  say "app shoot (integration_test, macOS)"
  defines=(--dart-define=SERVER="http://localhost:$MOCK_PORT" --dart-define=PARITY_DIR="$PARITY_DIR")
  [[ -n "$PARITY_ONLY" ]] && defines+=(--dart-define=PARITY_ONLY="$PARITY_ONLY")
  [[ -n "$PARITY_VIEWPORTS" ]] && defines+=(--dart-define=PARITY_VIEWPORTS="$PARITY_VIEWPORTS")
  [[ -n "$PARITY_THEMES" ]] && defines+=(--dart-define=PARITY_THEMES="$PARITY_THEMES")
  status=0
  (cd "$APP_DIR" && flutter test integration_test/parity_test.dart -d macos "${defines[@]}") \
    >"$PARITY_DIR/logs/app-shoot.log" 2>&1 || status=$?
  grep -E '^[0-9]{2}:[0-9]{2} \+|^parity:|error:' "$PARITY_DIR/logs/app-shoot.log" | grep -v 'warning' || true
  [[ $status == 0 ]] || say "the app shoot reported failures (continuing), see $PARITY_DIR/logs/app-shoot.log"
fi

cleanup
server_pid=""

say "diff"
[[ -d "$HERE/node_modules" ]] || (cd "$HERE" && npm ci --no-audit --no-fund --silent)
node "$HERE/diff.mjs" "$PARITY_DIR"
[[ "${PARITY_OPEN:-0}" == 1 ]] && open "$PARITY_DIR/report.html"
exit 0
