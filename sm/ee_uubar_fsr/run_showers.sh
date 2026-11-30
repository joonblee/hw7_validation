#!/usr/bin/env bash
# In an active Herwig 7 environment, place unweighted_events.lhe.gz next to
# this script and run ./run_showers.sh. Each output contains 1000 events.
set -euo pipefail
cd -- "$(dirname -- "$0")"
input=$PWD/unweighted_events.lhe.gz
out=$PWD/output
cards=$PWD
command -v Herwig >/dev/null || { echo "Activate the Herwig 7 environment first." >&2; exit 1; }
[[ -r "$input" ]] || { echo "Missing $input" >&2; exit 1; }

mkdir -p "$out"
work=$(mktemp -d "$out/run.XXXXXXXX")
cd "$work"
# Keep the run cards, .run files and logs here for diagnosis on failure.
trap 'rc=$?; if (( rc )); then echo "Failed. Run files and logs: $work" >&2; fi' EXIT
gzip -dc "$input" > born.lhe
n_born=$(awk '/^[[:space:]]*<event([[:space:]>])/ {n++} END {print n+0}' born.lhe)
[[ $n_born == 1 ]] || { echo "Expected one LHE event, found $n_born." >&2; exit 1; }
cp "$cards"/*.in .
seed=41001
for mode in angular_one dipole_one angular_full dipole_full; do
    echo "Running $mode (seed $seed)"
    Herwig read "$mode.in" > "$mode.read.log" 2>&1
    Herwig run "$mode.run" -s "$seed" > "$mode.run.log" 2>&1
    count=$(awk '$1 == "E" {n++} END {print n+0}' "$mode.hepmc")
    [[ $count == 1000 ]] || { echo "$mode wrote $count of 1000 events." >&2; exit 1; }
    seed=$((seed + 1))
done
mv -- *.hepmc "$out/"
cd "$out"
rm -rf -- "$work"
echo "Wrote four 1000-event HepMC files in $out"
