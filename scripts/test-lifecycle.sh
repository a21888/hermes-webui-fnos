#!/bin/bash
# Exercise the real lifecycle scripts against an isolated directory and port.
# Never touches /var/apps/hermes-webui or production port 8787.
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

mkdir -p "$WORK/target" "$WORK/etc" "$WORK/var" "$WORK/state"
tar -xzf "$FPK" -C "$WORK" cmd manifest app.tgz
for f in "$WORK"/cmd/*; do chmod +x "$f"; done
tar -xzf "$WORK/app.tgz" -C "$WORK/target"
mkdir -p "$WORK/target/ui/images"
cp "$WORK"/target/ui/images/*.png "$WORK/target/ui/images/" 2>/dev/null || true

export TRIM_APPDEST="$WORK/target"
export TRIM_PKGETC="$WORK/etc"
export TRIM_PKGVAR="$WORK/var"
export TRIM_APPDEST_OVERRIDE="$WORK/target"
export TRIM_PKGETC_OVERRIDE="$WORK/etc"
export TRIM_PKGVAR_OVERRIDE="$WORK/var"
export HERMES_WEBUI_PORT_OVERRIDE=18787
export HERMES_WEBUI_HEALTH_PORT=18787
export HERMES_WEBUI_STATE_DIR_OVERRIDE="$WORK/state"
export wizard_webui_password="placeholder-lifecycle-test-password"

bash "$WORK/cmd/install_callback"
bash "$WORK/cmd/main" start
bash "$WORK/cmd/main" status
HEALTH=$(curl -fsS --max-time 10 http://127.0.0.1:18787/health)
echo "$HEALTH" | grep -q '"status"'
bash "$WORK/cmd/main" stop
if curl -fsS --max-time 2 http://127.0.0.1:18787/health >/dev/null 2>&1; then
    echo "stop 后端口 18787 仍在响应" >&2
    exit 1
fi
echo "生命周期测试通过：安装回调、启动、状态、健康检查、停止。"
