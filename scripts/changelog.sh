#!/bin/sh
# Reads commit subjects (Conventional Commits) on stdin; prints release notes grouped by type, as Markdown.
subjects=$(cat)
section() {
  lines=$(printf '%s\n' "$subjects" | grep -E "$2" | sed -E 's/^[a-z]+(\([^)]*\))?!?: /- /')
  [ -n "$lines" ] && printf '### %s\n\n%s\n\n' "$1" "$lines"
  return 0
}
section "⚠️ Breaking changes" '^[a-z]+(\([^)]*\))?!:'
section "Features" '^feat(\([^)]*\))?:'
section "Fixes" '^fix(\([^)]*\))?:'
section "Performance" '^perf(\([^)]*\))?:'
