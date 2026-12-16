#!/usr/bin/env bash
# Compiles the hash-pinned requirements files CI installs from:
#   ci/requirements.in       -> ci/requirements.txt       (docpipe's dependencies and pytest)
#   ci/tools/pip-audit.in    -> ci/tools/pip-audit.txt
#   ci/tools/zizmor.in       -> ci/tools/zizmor.txt
# Run it from anywhere inside the repository after changing requirements.txt,
# pyproject.toml or a pin in an .in file:
#   ./ci/compile.sh          rewrite every .txt
#   ./ci/compile.sh --check  fail if a .txt differs from a fresh compile
# uv keeps the versions already pinned in each .txt and only resolves what
# changed. Packages published in the last 7 days are refused, so a freshly
# published (and possibly compromised) release does not reach CI at once.
# The launchers (docpipe.sh, docpipe.command, docpipe.bat) do not read these
# files: they still install from the top-level requirements.txt.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)/ci"

check=false
if [[ "${1:-}" == "--check" ]]; then
  check=true
elif [[ $# -gt 0 ]]; then
  echo "usage: $0 [--check]" >&2
  exit 2
fi

status=0
# requirements.txt is resolved for the oldest supported Python (3.10) across
# every platform, so one file serves the whole test matrix. The tools run on
# Python 3.14 only.
compile() {
  local input="$1" python="$2"
  local output="${input%.in}.txt"
  local target="$output"
  if $check; then
    target="$(mktemp)"
    cp "$output" "$target"
  fi
  uv pip compile --quiet --generate-hashes --emit-build-options --universal \
    --python-version "$python" --exclude-newer "7 days" "$input" -o "$target"
  if $check; then
    # The header names the output file; compare everything below it.
    if ! diff -u <(tail -n +3 "$output") <(tail -n +3 "$target"); then
      echo "ci/$output is out of date: run ./ci/compile.sh" >&2
      status=1
    fi
    rm -f "$target"
  fi
}

compile requirements.in 3.10
for input in tools/*.in; do
  compile "$input" 3.14
done
exit "$status"
