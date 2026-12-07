#!/bin/sh
# Regression test for scripts/redaction.sh: pipes a fixture of synthetic plan lines through it and
# compares with the expected output. Exits non-zero (and shows the diff) on any difference.
set -eu

dir=$(cd "$(dirname "$0")" && pwd)
actual=$(mktemp)
trap 'rm -f "$actual"' EXIT

"$dir/redaction.sh" < "$dir/testdata/redaction-input.txt" > "$actual"

if diff -u "$dir/testdata/redaction-expected.txt" "$actual"; then
  echo "redaction test passed ($(wc -l < "$dir/testdata/redaction-input.txt" | tr -d ' ') lines)"
else
  echo "redaction test FAILED: scripts/redaction.sh output differs from scripts/testdata/redaction-expected.txt" >&2
  exit 1
fi
