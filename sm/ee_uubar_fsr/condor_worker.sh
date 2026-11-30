#!/usr/bin/env bash
# DAG nodes run in the same campaign directory on shared storage.
set -eo pipefail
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
case "$stage" in
  shower)
    case "$sample" in
      angular_one) offset=0;; dipole_one) offset=1;;
      angular_full) offset=2;; dipole_full) offset=3;;
      *) exit 2;;
    esac
    seed=$((41001 + 4 * 10#$chunk + offset))
    cp "$src/common.in" "$src/$sample.in" .
    gzip -dc "$src/unweighted_events.lhe.gz" > born.lhe
    Herwig read "$sample.in"
    Herwig run "$sample.run" -s "$seed"
    awk '$1=="E"{n++} END{exit n!=1000}' "$sample.hepmc"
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
    for f in "$campaign"/results/*.yoda; do ln -s "$f" .; done
    python3 "$src/plot_rivet.py" .
    mv shower_comparison.pdf "$campaign/results/";;
  *) exit 2;;
esac
