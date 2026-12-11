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
b() { got=$(printf '%s\n' "$1" | ./bump-type.sh); [ "$got" = "$2" ] || { echo "FAIL bump: '$1' -> '$got' (want '$2')"; exit 1; }; }
b "docs: readme"                        ""
b "ci: x
chore(deps): y"                         ""
b "fix: crash"                          patch
b "perf(ui): faster"                    patch
b "fix: a
feat(menu): b"                          minor
b "feat!: new shortcut"                 major
b "refactor(core)!: drop api"           major
b "feat: x

BREAKING CHANGE: removed y"             major
b "Merge pull request #3 from x/feat
feature: not conventional"              ""
echo "ok bump"
notes=$(printf '%s\n' "feat: add hover (#4)" "fix(ui): raise one window (#7)" "docs: readme" "feat!: new shortcut" "perf: faster scan" | ./changelog.sh)
want='### ⚠️ Breaking changes

- new shortcut

### Features

- add hover (#4)

### Fixes

- raise one window (#7)

### Performance

- faster scan'
[ "$notes" = "$want" ] || { echo "FAIL changelog:"; echo "$notes"; exit 1; }
[ -z "$(printf '%s\n' "docs: x" "ci: y" | ./changelog.sh)" ] || { echo "FAIL changelog: non-release commits produced notes"; exit 1; }
echo "ok changelog"
