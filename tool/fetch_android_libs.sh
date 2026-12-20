#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

fetch_verified() {
  local url="$1" expected="$2" dest="$3" label="$4"
  if [[ -f "${dest}" ]]; then
    local actual
    actual="$(sha256sum "${dest}" | awk '{print $1}')"
    if [[ "${actual}" == "${expected}" ]]; then
      echo "${label} already present and verified."
      return
    fi
    echo "Existing ${label} has wrong hash, re-downloading..."
    rm -f "${dest}"
  fi
  mkdir -p "$(dirname "${dest}")"
  echo "Downloading ${label}..."
  curl -L --fail --silent --show-error -o "${dest}" "${url}"
  local actual
  actual="$(sha256sum "${dest}" | awk '{print $1}')"
  if [[ "${actual}" != "${expected}" ]]; then
    rm -f "${dest}"
    echo "SHA-256 mismatch for ${label}: expected ${expected}, got ${actual}" >&2
    exit 1
  fi
  echo "Saved ${dest}"
}

# Xray-core (libXray / AndroidLibXrayLite)
fetch_verified \
  "https://github.com/2dust/AndroidLibXrayLite/releases/download/v26.12.11/libv2ray.aar" \
  "228e169a49c44a7f49474c8eff900201c035f2e1abe16088dfeeaee491544d20" \
  "${ROOT}/android/app/libs/libv2ray.aar" \
  "libv2ray.aar"

# sing-box (libbox)
fetch_verified \
  "https://github.com/QUSAD-prod/sing_box/releases/download/libbox-for-1.1.1/libbox.aar" \
  "7c98aae94b7799a5bb0ec77ac204ae5a62c83bd5c51ebaa3c964209fd1dafde2" \
  "${ROOT}/android/libs/libbox.aar" \
  "libbox.aar"

# Strip the duplicate go/* classes and make the Go runtime load explicit.
python3 "${ROOT}/tool/prepare_dual_core_libs.py"
