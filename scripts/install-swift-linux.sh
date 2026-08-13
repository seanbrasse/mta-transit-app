#!/bin/bash
# Install the Swift toolchain on Linux by extracting the official Docker
# image's layers — no Docker daemon needed. Used in sandboxes where
# download.swift.org is unreachable but container registries are (e.g.
# Claude Code on the web), and by .claude/hooks/session-start.sh.
#
# Tries mirror.gcr.io, then ECR Public, then Docker Hub (rate-limited).
# Result: swift on PATH via /opt/swift-rootfs + /usr/local/bin/swift shim.
set -euo pipefail

SWIFT_TAG="${SWIFT_TAG:-6.3-noble}"
ROOTFS="${SWIFT_ROOTFS:-/opt/swift-rootfs}"
ARCH="$(uname -m)"
case "$ARCH" in
  x86_64) PLATFORM_ARCH="amd64" ;;
  aarch64) PLATFORM_ARCH="arm64" ;;
  *) echo "unsupported arch: $ARCH" >&2; exit 1 ;;
esac

if [ -x "$ROOTFS/usr/bin/swift" ] && [ -x /usr/local/bin/swift ] && /usr/local/bin/swift --version >/dev/null 2>&1; then
  echo "swift already installed at $ROOTFS"
  exit 0
fi

command -v node >/dev/null || { echo "node is required for JSON parsing" >&2; exit 1; }
json() { node -pe "const d=JSON.parse(require('fs').readFileSync(0,'utf8')); $1"; }

ACCEPT_INDEX="application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.list.v2+json"
ACCEPT_MANIFEST="application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json"

fetch_layers() { # registry_base repo auth_header...
  local reg="$1" repo="$2"; shift 2
  local index digest manifest
  index=$(curl -fsSL "$@" -H "Accept: ${ACCEPT_INDEX}" "${reg}/v2/${repo}/manifests/${SWIFT_TAG}") || return 1
  digest=$(echo "$index" | json "d.manifests.filter(m=>m.platform.architecture==='${PLATFORM_ARCH}'&&m.platform.os==='linux')[0].digest") || return 1
  manifest=$(curl -fsSL "$@" -H "Accept: ${ACCEPT_MANIFEST}" "${reg}/v2/${repo}/manifests/${digest}") || return 1
  LAYERS=$(echo "$manifest" | json 'd.layers.map(l=>l.digest).join(" ")') || return 1
  mkdir -p "$ROOTFS"
  local i=0 layer
  for layer in $LAYERS; do
    i=$((i+1))
    echo "  layer $i: ${layer:7:19}..."
    # Layers apply in order; later layers overwrite earlier ones, which
    # reproduces the image filesystem well enough for a toolchain.
    curl -fsSL --retry 3 "$@" "${reg}/v2/${repo}/blobs/${layer}" | tar -xz -C "$ROOTFS" 2>/dev/null || true
  done
}

ok=""
echo "Trying mirror.gcr.io..."
if fetch_layers "https://mirror.gcr.io" "library/swift"; then ok=1; fi

if [ -z "$ok" ]; then
  echo "Trying ECR Public..."
  ECR_TOK=$(curl -fsSL "https://public.ecr.aws/token/?scope=repository:docker/library/swift:pull" | json 'd.token') || true
  if [ -n "${ECR_TOK:-}" ] && fetch_layers "https://public.ecr.aws" "docker/library/swift" -H "Authorization: Bearer ${ECR_TOK}"; then ok=1; fi
fi

if [ -z "$ok" ]; then
  echo "Trying Docker Hub..."
  HUB_TOK=$(curl -fsSL "https://auth.docker.io/token?service=registry.docker.io&scope=repository:library/swift:pull" | json 'd.token')
  fetch_layers "https://registry-1.docker.io" "library/swift" -H "Authorization: Bearer ${HUB_TOK}"
fi

# The image shares the host's Ubuntu base (noble), so the bundled loader and
# libraries are self-consistent. Shim binaries to run against the extracted
# rootfs's libraries.
mkdir -p /usr/local/bin
for BIN in swift swiftc; do
  cat > "/usr/local/bin/${BIN}" <<SHIM
#!/bin/bash
export LD_LIBRARY_PATH="${ROOTFS}/usr/lib/swift/linux:${ROOTFS}/usr/lib/swift/host:${ROOTFS}/usr/lib/${ARCH}-linux-gnu:\${LD_LIBRARY_PATH:-}"
export PATH="${ROOTFS}/usr/bin:\$PATH"
exec "${ROOTFS}/usr/bin/${BIN}" "\$@"
SHIM
  chmod +x "/usr/local/bin/${BIN}"
done

echo "Verifying..."
/usr/local/bin/swift --version
echo "Swift installed. rootfs: $ROOTFS"
