#!/bin/bash
# 업데이트 서명·확인 / sign or verify an update zip. Usage: see scripts/sign-update/main.swift
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOOL="$(mktemp -d)"; trap 'rm -rf "$TOOL"' EXIT
swiftc -O -o "$TOOL/sign-update" "$ROOT/scripts/sign-update/main.swift" "$ROOT/Sources/DynamicMacNotch/App/UpdateSignature.swift"
"$TOOL/sign-update" "$@"
