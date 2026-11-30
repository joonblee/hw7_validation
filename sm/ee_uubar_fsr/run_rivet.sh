#!/usr/bin/env bash
# Usage: ./run_rivet.sh [HepMC directory] [results directory]
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
input=$(cd "${1:-$here/output}" && pwd)
mkdir -p "${2:-$here/rivet_results}"
results=$(cd "${2:-$here/rivet_results}" && pwd)
cd "$results"
export RIVET_ANALYSIS_PATH="$results:$here${RIVET_ANALYSIS_PATH:+:$RIVET_ANALYSIS_PATH}"
rivet-build RivetEE_UUBAR_FSR.so "$here/EE_UUBAR_FSR.cc"
for sample in angular_one dipole_one angular_full dipole_full; do
    file="$input/$sample.hepmc"
    if [[ ! -f "$file" && -f "$file.gz" ]]; then file="$file.gz"; fi
    [[ -s "$file" ]] || { echo "Missing $file" >&2; exit 1; }
    rivet -a "EE_UUBAR_FSR:MODE=${sample##*_}" -o "$sample.yoda" "$file"
done
python3 "$here/plot_rivet.py" "$results"
