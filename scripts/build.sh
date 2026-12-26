#!/bin/bash
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PACKAGE="$ROOT/packaging"
OUTPUT_DIR="$ROOT/dist"
UPSTREAM="${UPSTREAM:-https://github.com/nesquena/hermes-webui.git}"
PYTHON_RELEASE="${PYTHON_RELEASE:-20250918}"
PYTHON_VERSION="${PYTHON_VERSION:-3.12.11}"
PYTHON_SHA256="${PYTHON_SHA256:-ece4001b4fe88f5fb0dea8a08d84853bad13ebb7077b862a654ea9f2e01f48e6}"
VERSION="${1:-${HERMES_WEBUI_VERSION:-}}"
PACKAGE_REVISION="${PACKAGE_REVISION:-1}"
UPSTREAM_COMMIT="${UPSTREAM_COMMIT:-}"
APP_NAME=hermes-webui
BUILD_DIR="$(mktemp -d)"
trap 'rm -rf "$BUILD_DIR"' EXIT

need() { command -v "$1" >/dev/null 2>&1 || { echo "缺少命令: $1" >&2; exit 1; }; }
for cmd in git curl tar md5sum sha256sum python3; do need "$cmd"; done

git_remote() {
    git -c http.version=HTTP/1.1 ls-remote "$UPSTREAM" "$@"
}

if [ -z "$VERSION" ]; then
    echo "正在查询 Hermes WebUI 最新稳定版本..." >&2
    VERSION=$(git_remote 'refs/tags/v*' | awk -F/ '$NF ~ /^v[0-9]+\.[0-9]+\.[0-9]+$/ {print $NF}' | sort -V | tail -n1)
fi
case "$VERSION" in
    v[0-9]*[0-9]) ;;
    *) echo "版本格式必须为 vX.Y.Z: $VERSION" >&2; exit 1 ;;
esac

if [ -z "$UPSTREAM_COMMIT" ]; then
    echo "正在查询上游提交号..." >&2
    UPSTREAM_COMMIT=$(git_remote "$VERSION^{}" | cut -f1)
    [ -n "$UPSTREAM_COMMIT" ] || UPSTREAM_COMMIT=$(git_remote "$VERSION" | cut -f1)
fi
case "$UPSTREAM_COMMIT" in
    *[!0-9a-fA-F]*|'') echo "上游提交号无效: $UPSTREAM_COMMIT" >&2; exit 1 ;;
esac

# Prefer the GitHub source archive over git clone; it is smaller and faster on
# flaky links. Its root directory is verified against the requested tag.
SOURCE_DIR="$BUILD_DIR/source"
ARCHIVE_URL="https://codeload.github.com/nesquena/hermes-webui/tar.gz/refs/tags/$VERSION"
mkdir -p "$SOURCE_DIR"
curl --http1.1 -fsSL --retry 5 --retry-all-errors "$ARCHIVE_URL" -o "$BUILD_DIR/source.tar.gz"
tar -xzf "$BUILD_DIR/source.tar.gz" -C "$SOURCE_DIR" --strip-components=1
EXPECTED_ROOT="hermes-webui-${VERSION#v}"
ACTUAL_ROOT=$(python3 -c 'import tarfile,sys; t=tarfile.open(sys.argv[1]); print(t.next().name.split("/")[0])' "$BUILD_DIR/source.tar.gz")
[ "$ACTUAL_ROOT" = "$EXPECTED_ROOT" ] || { echo "上游归档根目录异常: $ACTUAL_ROOT != $EXPECTED_ROOT" >&2; exit 1; }
rm -rf "$SOURCE_DIR/.git" "$SOURCE_DIR/.github" "$SOURCE_DIR/tests"
find "$SOURCE_DIR" -type d -name __pycache__ -prune -exec rm -rf {} +
rm -f "$SOURCE_DIR/requirements-dev.txt" "$SOURCE_DIR/pytest.ini"

# Verify the exact commit recorded by git ls-remote via the tag archive.
mkdir -p "$BUILD_DIR/package"
cp -a "$SOURCE_DIR/." "$BUILD_DIR/package/"

RUNTIME_ARCHIVE="$BUILD_DIR/python.tar.gz"
RUNTIME_URL="https://github.com/astral-sh/python-build-standalone/releases/download/${PYTHON_RELEASE}/cpython-${PYTHON_VERSION}%2B${PYTHON_RELEASE}-x86_64-unknown-linux-gnu-install_only.tar.gz"
CACHE_DIR="${HERMES_WEBUI_BUILD_CACHE:-$ROOT/.cache}"
mkdir -p "$CACHE_DIR"
CACHED_RUNTIME="$CACHE_DIR/python-${PYTHON_VERSION}-${PYTHON_RELEASE}.tar.gz"
if [ ! -f "$CACHED_RUNTIME" ] || ! echo "$PYTHON_SHA256  $CACHED_RUNTIME" | sha256sum -c - >/dev/null 2>&1; then
    rm -f "$CACHED_RUNTIME.tmp"
    curl --http1.1 -fsSL --retry 5 --retry-all-errors "$RUNTIME_URL" -o "$CACHED_RUNTIME.tmp"
    echo "$PYTHON_SHA256  $CACHED_RUNTIME.tmp" | sha256sum -c -
    mv "$CACHED_RUNTIME.tmp" "$CACHED_RUNTIME"
fi
cp "$CACHED_RUNTIME" "$RUNTIME_ARCHIVE"
echo "$PYTHON_SHA256  $RUNTIME_ARCHIVE" | sha256sum -c -
tar -xzf "$RUNTIME_ARCHIVE" -C "$BUILD_DIR/package"
"$BUILD_DIR/package/python/bin/python3" -m pip install --disable-pip-version-check --no-cache-dir -r "$SOURCE_DIR/requirements.txt"
find "$BUILD_DIR/package/python" -type d -name __pycache__ -prune -exec rm -rf {} +

for item in app/ui/config app/ui/images/64.png app/ui/images/256.png app/fnos-start.sh.template; do
    test -f "$PACKAGE/$item"
done
cp -a "$PACKAGE/app/." "$BUILD_DIR/package/"
MANIFEST_VERSION="${VERSION#v}.$PACKAGE_REVISION"

cat > "$BUILD_DIR/manifest" <<EOF
appname=$APP_NAME
version=$MANIFEST_VERSION
display_name=Hermes WebUI
platform=x86
maintainer=nesquena
maintainer_url=https://github.com/nesquena/hermes-webui
distributor=local-fnos-build
os_min_version=1.1.8
desktop_uidir=ui
desktop_applaunchname=hermes-webui.Application
service_port=8787
checkport=true
disable_authorization_path=true
desc=本机 Hermes Agent 的完整网页界面：聊天、会话、技能、记忆、任务与工作区。共享现有 Hermes 配置，不另建模型或密钥。
changelog=Hermes WebUI $VERSION；fnOS 包修订 $PACKAGE_REVISION。
source=thirdparty
checksum=placeholder
EOF
printf '%s  %s\n' "$UPSTREAM_COMMIT" "$VERSION" > "$BUILD_DIR/UPSTREAM_VERSION"

mkdir -p "$BUILD_DIR/cmd" "$BUILD_DIR/config" "$BUILD_DIR/wizard"
cp -a "$PACKAGE/cmd/." "$BUILD_DIR/cmd/"
cp -a "$PACKAGE/config/." "$BUILD_DIR/config/"
cp -a "$PACKAGE/wizard/." "$BUILD_DIR/wizard/"
cp -a "$PACKAGE/ICON.PNG" "$PACKAGE/ICON_256.PNG" "$BUILD_DIR/"

python3 - <<'PY' "$BUILD_DIR"
import hashlib, tarfile, sys
from pathlib import Path
root = Path(sys.argv[1])
with tarfile.open(root / "app.tgz", "w:gz", format=tarfile.GNU_FORMAT) as tar:
    for p in sorted((root / "package").rglob("*")):
        if p.is_symlink() or p.is_file() or p.is_dir():
            tar.add(p, arcname=p.relative_to(root / "package").as_posix(), recursive=False)
print(hashlib.md5((root / "app.tgz").read_bytes()).hexdigest())
PY
CHECKSUM=$(md5sum "$BUILD_DIR/app.tgz" | cut -d' ' -f1)
sed -i "s/^checksum=.*/checksum=$CHECKSUM/" "$BUILD_DIR/manifest"
# Remove the uncompressed staging tree; app.tgz is the payload.
rm -rf "$BUILD_DIR/package"
mkdir -p "$OUTPUT_DIR"
ARTIFACT="$OUTPUT_DIR/${APP_NAME}_${MANIFEST_VERSION}_x86.fpk"
rm -f "$ARTIFACT"
python3 - <<'PY' "$BUILD_DIR" "$ARTIFACT"
import tarfile, sys
from pathlib import Path
root, out = Path(sys.argv[1]), Path(sys.argv[2])
with tarfile.open(out, "w:gz", format=tarfile.GNU_FORMAT) as tar:
    for p in sorted(root.rglob("*")):
        if p.is_file() or p.is_dir():
            tar.add(p, arcname=p.relative_to(root).as_posix(), recursive=False)
PY

(cd "$OUTPUT_DIR" && sha256sum "$(basename "$ARTIFACT")" > "$(basename "$ARTIFACT").sha256")
{
    echo "ARTIFACT=$ARTIFACT"
    echo "VERSION=$VERSION"
    echo "PACKAGE_VERSION=$MANIFEST_VERSION"
    echo "UPSTREAM_COMMIT=$UPSTREAM_COMMIT"
    echo "SHA256=$(cut -d' ' -f1 "$ARTIFACT.sha256")"
    echo "SIZE=$(stat -c%s "$ARTIFACT")"
} > "$ROOT/dist/build.env"
echo "Built: $ARTIFACT"
cat "$ROOT/dist/build.env"
