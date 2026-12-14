#!/usr/bin/env bash
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
ssl="$root/build/host-openssl3"
mkdir -p "$ssl"
cd "$ssl"

downloads="$(mktemp -d "$ssl/.rpms.XXXXXXXX")"
trap 'rm -f -- "$downloads"/openssl3-*.rpm; rmdir -- "$downloads"' EXIT

dnf download --arch="$(uname -m)" --destdir="$downloads" \
  openssl3-devel openssl3-devel-engine openssl3-libs

packages=("$downloads"/openssl3-*.rpm)
rpm -K "${packages[@]}"
for package in "${packages[@]}"; do
  rpm2cpio "$package" | cpio -idmu --quiet \
    './usr/include/openssl/*' './usr/lib64/libssl.so*' './usr/lib64/libcrypto.so*'
done
