#!/usr/bin/env bash
# The checks that prove this project works: tests, typecheck, and the end-to-end script
# that walks the demo path in a real browser against the real API, recording a screen
# video of it. Exits non-zero when anything fails.
#
# Keep it fast enough to run often (a few minutes at most), stop any server it starts
# before it exits, and never make a check pass by skipping, weakening or special-casing it.
set -euo pipefail
cd "$(dirname "$0")"

MATLAB="${MATLAB:-/Applications/MATLAB_R2026b.app/bin/matlab}"
mkdir -p .kit/logs
# Unit tests (measurement harness first, then every plugin's tests) and validateAudioPlugin on every plugin in src/.
mkdir -p build
"$MATLAB" -batch "addpath('src','tools'); generateAudioPlugin('-vst3','-outdir','build','Lilt'); r = runtests('tests'); disp(table(r)); assertSuccess(r); \
  f = dir('src/*.m'); for k = 1:numel(f), [~,n] = fileparts(f(k).name); \
  if any(strcmp(superclasses(n),'audioPlugin')), validateAudioPlugin('-nomex', n); end, end" \
  > .kit/logs/check-matlab.log 2>&1 || { tail -n 40 .kit/logs/check-matlab.log; echo "check.sh: MATLAB checks FAILED"; exit 1; }
tail -n 15 .kit/logs/check-matlab.log

# Evidence labels: once evidence/EVAL_PLAN.md exists, the public text (README, submission text,
# video script) must label every evidence claim for its kind.
if [ -f evidence/EVAL_PLAN.md ] && [ -f evidence_lint.py ]; then
  python3 -I evidence_lint.py
fi

echo "check.sh: all checks passed"
