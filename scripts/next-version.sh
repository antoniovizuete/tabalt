#!/bin/sh
# Usage: next-version.sh <last-version|""> <major|minor|patch>  ->  prints next X.Y.Z
set -e
last="${1#v}"; last="${last:-0.0.0}"
echo "$last" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "not semver: $1" >&2; exit 1; }
IFS=. read -r ma mi pa <<EOV
$last
EOV
case "$2" in
  major) echo "$((ma + 1)).0.0" ;;
  minor) echo "$ma.$((mi + 1)).0" ;;
  patch) echo "$ma.$mi.$((pa + 1))" ;;
  *) echo "bump must be major|minor|patch" >&2; exit 1 ;;
esac
