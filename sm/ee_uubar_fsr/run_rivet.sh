#!/usr/bin/env bash
# Usage: ./run_rivet.sh [HepMC directory] [results directory]
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
input=$(cd "${1:-$here/output}" && pwd)
mkdir -p "${2:-$here/rivet_results}"
results=$(cd "${2:-$here/rivet_results}" && pwd)
cd "$results"
source "$here/rivet_common.sh"
export RIVET_ANALYSIS_PATH="$results:$here${RIVET_ANALYSIS_PATH:+:$RIVET_ANALYSIS_PATH}"
rivet-build RivetEE_UUBAR_FSR.so "$here/EE_UUBAR_FSR.cc"
for sample in angular_one dipole_one angular_full dipole_full; do
    run_sample "$sample" "$input" "$results/$sample.yoda"
done
python3 "$here/plot_rivet.py" "$results"
