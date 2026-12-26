#!/bin/bash
# Hermetic lifecycle test: runs on both fnOS and GitHub Actions runners using
# only the Python runtime bundled inside the .fpk. Never touches production.
set -euo pipefail
FPK="${1:-}"
[ -n "$FPK" ] && [ -f "$FPK" ] || { echo "用法: $0 <file.fpk>" >&2; exit 1; }

WORK="$(mktemp -d)"
cleanup() {
    if [ -f "$WORK/var/hermes-webui.pid" ]; then
        PID="$(cat "$WORK/var/hermes-webui.pid")"
        kill -TERM "$PID" 2>/dev/null || true
        sleep 2
        kill -KILL "$PID" 2>/dev/null || true
    fi
    rm -rf "$WORK"
}
trap cleanup EXIT

mkdir -p "$WORK/target" "$WORK/etc" "$WORK/var" "$WORK/state" "$WORK/workspace" "$WORK/agent-home/hermes-agent"
tar -xzf "$FPK" -C "$WORK" cmd manifest app.tgz
for f in "$WORK"/cmd/*; do chmod +x "$f"; done
tar -xzf "$WORK/app.tgz" -C "$WORK/target"

# A minimal empty run_agent.py keeps WebUI in browser-only startup mode without
# requiring Hermes Agent on the CI runner; our local Hermes check runs separately.
touch "$WORK/agent-home/hermes-agent/run_agent.py"

PORT=$((18000 + (RANDOM % 20000)))
export TRIM_APPDEST="$WORK/target"
export TRIM_PKGETC="$WORK/etc"
export TRIM_PKGVAR="$WORK/var"
export TRIM_APPDEST_OVERRIDE="$WORK/target"
export TRIM_PKGETC_OVERRIDE="$WORK/etc"
export TRIM_PKGVAR_OVERRIDE="$WORK/var"
export HERMES_HOME_DIR_OVERRIDE="$WORK/agent-home"
export HERMES_AGENT_DIR_OVERRIDE="$WORK/agent-home/hermes-agent"
export HERMES_PYTHON_OVERRIDE="$WORK/target/python/bin/python3"
export WORKSPACE_DIR_OVERRIDE="$WORK/workspace"
export HOME_OVERRIDE="$WORK"
export HERMES_WEBUI_PORT_OVERRIDE="$PORT"
export HERMES_WEBUI_HEALTH_PORT="$PORT"
export HERMES_WEBUI_STATE_DIR_OVERRIDE="$WORK/state"
export wizard_webui_password="placeholder-lifecycle-test-password"

bash "$WORK/cmd/install_callback"
bash "$WORK/cmd/main" start
bash "$WORK/cmd/main" status
curl -fsS --max-time 10 "http://127.0.0.1:$PORT/health" | grep -q '"status"'
curl -fsS --max-time 10 "http://127.0.0.1:$PORT/login" | grep -q 'password'
bash "$WORK/cmd/main" stop
if curl -fsS --max-time 2 "http://127.0.0.1:$PORT/health" >/dev/null 2>&1; then
    echo "stop 后测试端口 $PORT 仍在响应" >&2
    exit 1
fi
echo "生命周期测试通过：安装回调、启动、状态、健康与登录页、停止（端口 $PORT）。"
