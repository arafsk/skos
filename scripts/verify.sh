#!/usr/bin/env bash
# Runs every check. Prints PASS/FAIL per step; exits non-zero if any fail.
cd "$(dirname "$0")/.." || exit 1
fail=0
step() { local name="$1"; shift; if "$@" >/tmp/skos-verify.log 2>&1; then echo "PASS: $name"; else echo "FAIL: $name"; tail -n 15 /tmp/skos-verify.log; fail=1; fi; }

step "scripts are valid shell" bash -c 'for f in scripts/*.sh base-image/*.sh; do bash -n "$f" || exit 1; done'
step "JSON files are valid" bash -c 'python3 -c "import json,sys; [json.load(open(f)) for f in [\"opencode.json\"]]"'
if [ "$(uname -s)" = "Darwin" ]; then
  step "plist files are valid" bash -c 'plutil -lint packaging/Info.plist packaging/Entitlements.plist'
  step "swift build" swift build
  step "swift test" swift test
  step "app bundle builds and signs" scripts/build_app.sh
else
  echo "SKIP: Swift steps (not on macOS)"
fi
[ "$fail" = 0 ] && echo "ALL CHECKS PASSED" || { echo "SOME CHECKS FAILED"; exit 1; }
