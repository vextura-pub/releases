#!/bin/sh
# Installs vexctl from the latest release of this repository into $VEXCTL_DIR (default ~/.local/bin).
# Verifies the SHA-256 checksum before installing. Usage: curl -fsSL <raw url>/install.sh | sh
set -eu
REPO="vextura-pub/releases"
DIR="${VEXCTL_DIR:-$HOME/.local/bin}"
os=$(uname -s | tr '[:upper:]' '[:lower:]')
case "$(uname -m)" in x86_64|amd64) arch=amd64 ;; arm64|aarch64) arch=arm64 ;; *) echo "unsupported arch $(uname -m)" >&2; exit 1 ;; esac
case "$os" in darwin|linux) ;; *) echo "unsupported OS $os" >&2; exit 1 ;; esac
asset="vexctl_${os}_${arch}.tar.gz"
base="https://github.com/$REPO/releases/latest/download"
tmp=$(mktemp -d); trap 'rm -r "$tmp"' EXIT
curl -fsSL -o "$tmp/$asset" "$base/$asset"
curl -fsSL -o "$tmp/SHA256SUMS" "$base/SHA256SUMS"
want=$(grep " $asset\$" "$tmp/SHA256SUMS" | cut -d' ' -f1)
if command -v sha256sum >/dev/null 2>&1; then got=$(sha256sum "$tmp/$asset" | cut -d' ' -f1); else got=$(shasum -a 256 "$tmp/$asset" | cut -d' ' -f1); fi
[ -n "$want" ] && [ "$want" = "$got" ] || { echo "checksum mismatch for $asset" >&2; exit 1; }
tar -xzf "$tmp/$asset" -C "$tmp"
mkdir -p "$DIR"; install -m 0755 "$tmp/vexctl" "$DIR/vexctl"
[ "$os" = darwin ] && xattr -d com.apple.quarantine "$DIR/vexctl" 2>/dev/null || true
# vexctl generate's channel (the codegen core, the language implementers and their checksums in index.json)
if [ -d "$tmp/codegen" ]; then
  ch="${VEX_VEXCTL_CODEGEN_CHANNEL:-${VEX_VEXCTL_STORE_DSN:-$HOME/.vex/v2}/codegen}"
  mkdir -p "$ch"; cp -R "$tmp/codegen/." "$ch/"; chmod 0755 "$ch"/vex-codegen*
  [ "$os" = darwin ] && xattr -dr com.apple.quarantine "$ch" 2>/dev/null || true
  echo "vexctl generate channel installed to $ch"
fi
echo "vexctl installed to $DIR/vexctl"
case ":$PATH:" in *":$DIR:"*) ;; *) echo "add $DIR to your PATH" ;; esac
