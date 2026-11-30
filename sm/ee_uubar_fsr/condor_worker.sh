#!/usr/bin/env bash
# Condor starts in its scratch directory. The executable is the shared snapshot.
set -eo pipefail
cd -- "$(dirname -- "$0")/.."
campaign=$PWD
src=$campaign/source
if [[ -n ${FSR_ACTIVATE:-} ]]; then source "$FSR_ACTIVATE"; fi
set -u
stage=$1
sample=$2
chunk=$3
work=$(mktemp -d "$campaign/work/worker.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
cd "$work"
source "$src/shower_common.sh"
case "$stage" in
  build_pythia)
    build_pythia "$src" pythia_shower
    mv pythia_shower "$campaign/plugin/"
    exit 0;;
  shower)
    seed=$(shower_seed "$sample" "$chunk")
    run_shower "$src" "$sample" "$seed" "$campaign/plugin/pythia_shower"
    mv "$sample.hepmc" "$campaign/hepmc/$chunk/$sample.hepmc"
    exit 0;;
esac
source "$src/rivet_common.sh"
export RIVET_ANALYSIS_PATH="$campaign/plugin:$src${RIVET_ANALYSIS_PATH:+:$RIVET_ANALYSIS_PATH}"
check_count() {
    python3 - "$1" "$2" <<'PY'
import sys, yoda
objects = yoda.read(sys.argv[1])
count = objects['/RAW/_EVTCOUNT'].numEntries()
if count != int(sys.argv[2]):
    raise SystemExit(f"{sys.argv[1]} contains {count} events, expected {sys.argv[2]}")
PY
}
case "$stage" in
  build)
    rivet-build RivetEE_UUBAR_FSR.so "$src/EE_UUBAR_FSR.cc"
    mv RivetEE_UUBAR_FSR.so "$campaign/plugin/";;
  rivet)
    run_sample "$sample" "$campaign/hepmc/$chunk" "$work/$sample.yoda"
    check_count "$sample.yoda" 1000
    mv "$sample.yoda" "$campaign/yoda/$chunk/";;
  merge)
    files=()
    for i in {0..99}; do
      printf -v index '%03d' "$i"
      files+=("$campaign/yoda/$index/$sample.yoda")
    done
    rivet-merge -e -o "$sample.yoda" "${files[@]}"
    check_count "$sample.yoda" 100000
    mv "$sample.yoda" "$campaign/results/";;
  plot)
    for model in "${shower_samples[@]}"; do
      file="$campaign/results/$model.yoda"
      check_count "$file" 100000
      ln -s "$file" .
    done
    env -u FSR_ACTIVATE "$src/plot_rivet.sh" .
    mv shower_comparison.pdf "$campaign/results/";;
  *) exit 2;;
esac
