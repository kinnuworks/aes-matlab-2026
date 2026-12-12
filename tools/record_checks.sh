#!/usr/bin/env bash
# Runs the plugin's checks from a clean build and writes what they printed to
# evidence/checks.txt: the test table, validateAudioPlugin (with its MEX test) and
# the VST3 and AU builds. Run it on the commit you want the record for.
set -euo pipefail
cd "$(dirname "$0")/.."
MATLAB="${MATLAB:-/Applications/MATLAB_R2026b.app/bin/matlab}"
out=evidence/checks.txt
tmp=$(mktemp -d)
"$MATLAB" -batch "addpath('src'); disp(version); \
  generateAudioPlugin('-vst3','-outdir','$tmp','Lilt'); generateAudioPlugin('-au','-outdir','$tmp','Lilt'); \
  d = dir('$tmp'); disp({d(~startsWith({d.name},'.')).name}); \
  validateAudioPlugin Lilt; \
  r = runtests('tests/LiltTest.m'); disp(table(r)); assertSuccess(r)" > "$tmp/log.txt" 2>&1
{
  echo "Checks run on commit $(git rev-parse --short HEAD) ($(git log -1 --format=%s | cut -c1-70))"
  echo "Run at $(date -u '+%Y-%m-%d %H:%M UTC') by tools/record_checks.sh on macOS $(sw_vers -productVersion), $(uname -m)"
  echo
  grep -v '^\s*$' "$tmp/log.txt" | sed 's/  *{1×1 struct}//' | sed "s#$tmp#<outdir>#g"
} > "$out"
rm -rf "$tmp"
echo "wrote $out"
