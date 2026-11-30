#!/usr/bin/env bash
# No arguments runs all six samples. Pass sample names to run a subset.
set -euo pipefail
cards=$(cd "$(dirname "$0")" && pwd)
source "$cards/shower_common.sh"
out=$cards/output
modes=("$@")
if (( ! ${#modes[@]} )); then modes=("${shower_samples[@]}"); fi
mkdir -p "$out"
work=$(mktemp -d "$out/run.XXXXXXXX")
cd "$work"
trap 'rc=$?; if (( rc )); then echo "Failed. Run files and logs: $work" >&2; fi' EXIT
for mode in "${modes[@]}"; do
    seed=$(shower_seed "$mode" 0)
    if [[ $mode == pythia_* && ! -x $work/pythia_shower ]]; then
        build_pythia "$cards" "$work/pythia_shower"
    fi
    echo "Running $mode (seed $seed)"
    run_shower "$cards" "$mode" "$seed" "$work/pythia_shower" > "$mode.run.log" 2>&1
done
for mode in "${modes[@]}"; do mv "$mode.hepmc" "$out/"; done
cd "$out"
rm -rf -- "$work"
echo "Wrote ${#modes[@]} 1000-event HepMC files in $out"
