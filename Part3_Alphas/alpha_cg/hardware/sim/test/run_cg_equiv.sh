#!/usr/bin/env bash
# Cycle-by-cycle equivalence: baseline vs alpha_cg on the same stimulus.
# Usage: run_cg_equiv.sh [nseeds]   (real data + nseeds random seeds)
#        CG_RTL=<dir> overrides the alpha_cg verilog dir (used for mutation tests).
set -euo pipefail
NSEEDS=${1:-3}
CG_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"     # Part3_Alphas/alpha_cg/hardware/sim
REPO="$(cd "$CG_DIR/../../../.." && pwd)"                       # repository root
BASE_DIR="$REPO/Part1_Vanilla/hardware/sim"                     # vanilla design, the baseline
CG_RTL=${CG_RTL:-$CG_DIR/../verilog}
MON="$CG_DIR/test/cg_trace_mon.v"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
# Each copy keeps the verilog/ + sim/ layout so the ../verilog paths in filelist resolve.
# The vanilla core_tb.v reads activation.txt and weight_kij0-8.txt from sim/; alpha_cg's
# reads input.txt and a packed weight.txt from sim/sys_data/. Both generators make the
# same data for the same seed, each in its own format.
mkdir -p "$WORK/b/sim" "$WORK/g/sim/sys_data"
cp -r "$BASE_DIR/../verilog" "$WORK/b/verilog"; cp "$BASE_DIR/filelist" "$WORK/b/sim/"
cp -r "$CG_RTL" "$WORK/g/verilog"; cp "$CG_DIR/filelist" "$WORK/g/sim/"
(cd "$WORK/b/sim" && iverilog -g2012 -o c -c filelist "$MON")
(cd "$WORK/g/sim" && iverilog -g2012 -o c -c filelist "$MON")
FAILS=0
run () {  # $1 = case name; sys_data already in place in both dirs
  (cd "$WORK/b/sim" && vvp c > log 2>&1); (cd "$WORK/g/sim" && vvp c > log 2>&1)
  if cmp -s "$WORK/b/sim/cg_trace.txt" "$WORK/g/sim/cg_trace.txt"; then
    echo "SAME  $1  ($(grep -c ' W ' "$WORK/b/sim/cg_trace.txt") ofifo writes, $(wc -l < "$WORK/b/sim/cg_trace.txt") lines)"
  else
    echo "DIFF  $1  first difference:"; diff "$WORK/b/sim/cg_trace.txt" "$WORK/g/sim/cg_trace.txt" | head -4
    FAILS=$((FAILS+1))
  fi
}
cp "$BASE_DIR"/activation.txt "$BASE_DIR"/weight_kij[0-8].txt "$BASE_DIR"/psum.txt "$WORK/b/sim/"
cp "$CG_DIR"/sys_data/*.txt "$WORK/g/sim/sys_data/"
run real
for s in $(seq 1 "$NSEEDS"); do
  python3 "$REPO/Part1_Vanilla/software/gen_random.py" "$WORK/b/sim" "$s" > /dev/null
  python3 "$REPO/Part3_Alphas/alpha_cg/software/gen_random.py" "$WORK/g/sim/sys_data" "$s" > /dev/null
  run "seed$s"
done
[ "$FAILS" -eq 0 ] && echo "Cycle-equivalent to baseline on all $((NSEEDS+1)) cases." || { echo "$FAILS case(s) differ"; exit 1; }
