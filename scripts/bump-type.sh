#!/bin/sh
# Reads commit messages (Conventional Commits) on stdin; prints major|minor|patch, or nothing if no release is needed.
msgs=$(cat)
if printf '%s\n' "$msgs" | grep -Eq '^[a-z]+(\([^)]*\))?!:|^BREAKING[ -]CHANGE:'; then echo major
elif printf '%s\n' "$msgs" | grep -Eq '^feat(\([^)]*\))?:'; then echo minor
elif printf '%s\n' "$msgs" | grep -Eq '^(fix|perf)(\([^)]*\))?:'; then echo patch
fi
