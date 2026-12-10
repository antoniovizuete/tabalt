#!/bin/sh
set -e
cd "$(dirname "$0")"
t() { got=$(./next-version.sh "$1" "$2"); [ "$got" = "$3" ] || { echo "FAIL: $1 $2 -> $got (want $3)"; exit 1; }; }
t ""        patch 0.0.1
t ""        minor 0.1.0
t v1.2.3    patch 1.2.4
t v1.2.3    minor 1.3.0
t v1.2.3    major 2.0.0
t 0.9.9     minor 0.10.0
! ./next-version.sh v1.2 patch 2>/dev/null || { echo "FAIL: accepted non-semver"; exit 1; }
! ./next-version.sh v1.2.3 bogus 2>/dev/null || { echo "FAIL: accepted bad bump"; exit 1; }
echo "ok"
