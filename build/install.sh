#!/bin/sh
# SPDX-FileCopyrightText: 2026 mnnoee
# SPDX-License-Identifier: Apache-2.0
#
# Generic JealousVault installer for any Linux distribution.
# Replaces the eight manual commands from docs/install.md (download the
# binary for the machine architecture, fetch SHA256SUMS, SHA256SUMS.sig
# and allowed_signers, verify the checksum and the SSH release signature,
# install the binary) with one script that refuses to install anything
# unless both checks pass. Works on any distro: it does not use the
# system package manager for jealous-vault itself.
#
# Usage:
#   install.sh [--prefix DIR] VERSION
#
# Options:
#   --prefix DIR  install directory (default /usr/local/bin)
#
# Environment overrides for mirrors and lab installs:
#   BASE  release asset base
#         (default https://github.com/mnnoee/jealous-vault/releases/download/$VERSION)
#   SIGNERS  URL of the allowed_signers file
#         (default https://raw.githubusercontent.com/mnnoee/jealous-vault/master/build/allowed_signers)
#
# Requires: curl or wget, sha256sum (coreutils), ssh-keygen (openssh), install.
set -eu

prefix=/usr/local/bin
version=

usage() {
	echo "usage: $0 [--prefix DIR] VERSION" >&2
	exit 2
}

while [ "$#" -gt 0 ]; do
	case "$1" in
	--prefix)
		[ "$#" -ge 2 ] || usage
		prefix=$2
		shift 2
		;;
	--help)
		sed -n '2,26p' "$0" | sed 's/^# \{0,1\}//'
		exit 0
		;;
	-*)
		echo "unknown option: $1" >&2
		usage
		;;
	*)
		[ -z "$version" ] || usage
		version=$1
		shift
		;;
	esac
done

[ -n "$version" ] || usage
case "$version" in
[0-9]*.[0-9]*.[0-9]*) ;;
*)
	echo "version must look like 1.2.3, got: $version" >&2
	exit 2
	;;
esac

: "${BASE:=https://github.com/mnnoee/jealous-vault/releases/download/$version}"
: "${SIGNERS:=https://raw.githubusercontent.com/mnnoee/jealous-vault/master/build/allowed_signers}"

case "$(uname -m)" in
x86_64) arch=amd64 ;;
aarch64 | arm64) arch=arm64 ;;
*)
	echo "unsupported architecture: $(uname -m) (release assets: amd64, arm64)" >&2
	exit 1
	;;
esac

for tool in sha256sum ssh-keygen install; do
	if ! command -v "$tool" >/dev/null 2>&1; then
		echo "$tool is required (coreutils and openssh provide it)" >&2
		exit 1
	fi
done

fetch() {
	if command -v curl >/dev/null 2>&1; then
		curl -fL --retry 3 -o "$2" "$1"
	elif command -v wget >/dev/null 2>&1; then
		wget -O "$2" "$1"
	else
		echo "curl or wget is required to download the release" >&2
		exit 1
	fi
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT INT TERM

asset="jealous-vault-linux-$arch"
echo "==> downloading JealousVault $version ($arch) from $BASE"
fetch "$BASE/$asset" "$tmp/$asset"
fetch "$BASE/SHA256SUMS" "$tmp/SHA256SUMS"
fetch "$BASE/SHA256SUMS.sig" "$tmp/SHA256SUMS.sig"
fetch "$SIGNERS" "$tmp/allowed_signers"

echo "==> verifying checksum"
grep "  $asset\$" "$tmp/SHA256SUMS" >/dev/null || {
	echo "no checksum for $asset in SHA256SUMS" >&2
	exit 1
}
(
	cd "$tmp"
	grep "  $asset\$" SHA256SUMS | sha256sum -c -
)

echo "==> verifying release signature"
ssh-keygen -Y verify \
	-f "$tmp/allowed_signers" \
	-I release \
	-n jealous-vault-release \
	-s "$tmp/SHA256SUMS.sig" <"$tmp/SHA256SUMS"

if [ "$(id -u)" -ne 0 ] && [ ! -w "$prefix" ]; then
	if command -v sudo >/dev/null 2>&1; then
		SUDO=sudo
	else
		echo "cannot write $prefix: run as root or install sudo" >&2
		exit 1
	fi
else
	SUDO=
fi

echo "==> installing to $prefix/jealous-vault"
$SUDO install -d "$prefix"
$SUDO install -m 0755 "$tmp/$asset" "$prefix/jealous-vault"
"$prefix/jealous-vault" version

cat <<EOF

Installed. restic is a runtime dependency and is not installed
automatically on any distribution (same as the deb package):

  apt-get install restic | dnf install restic | pacman -S restic | apk add restic

Next steps are the same everywhere; \`install\` picks systemd, cron,
OpenRC or runit from the detected init system:

  sudo jealous-vault init \\
    --repo s3:https://s3.example.com/backup/host1 \\
    --paths /etc,/home,/var/www \\
    --profile host
  sudo jealous-vault install
  sudo jealous-vault doctor

EOF
