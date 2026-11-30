#!/usr/bin/env bash
# Submit from a host with DAGMan and shared access to the tamsa installation.
set -euo pipefail
src=$(cd "$(dirname "$0")" && pwd)
source "$src/shower_common.sh"
campaign=${1:-$src/condor_$(date +%Y%m%d_%H%M%S)}
image=${FSR_IMAGE:-/data6/Users/joonblee/hw_singularity/herwig_sandbox}
activate=${FSR_ACTIVATE:-/data6/Users/joonblee/hw_singularity/bin/activate}
bind=${FSR_BIND:-/data6/Users/joonblee:/data6/Users/joonblee}
n=$(gzip -dc "$src/unweighted_events.lhe.gz" | awk '/^[[:space:]]*<event([[:space:]>])/{n++} END{print n+0}')
[[ $n == 1 ]] || { echo "Expected a single LHE event, found $n" >&2; exit 1; }
# Colon-separated shared hepmc/ directories, searched in order.
IFS=: read -ra hepmc_dirs <<< "${FSR_HEPMC_DIRS:-}"
for i in "${!hepmc_dirs[@]}"; do hepmc_dirs[i]=$(cd "${hepmc_dirs[i]}" && pwd); done
if (( ${#hepmc_dirs[@]} )) && [[ -n ${FSR_HERWIG_RESULTS:-} ]]; then
  echo "Choose either existing HepMC inputs or merged Herwig YODAs." >&2
  exit 1
fi
previous=
samples=("${shower_samples[@]}")
if [[ -n ${FSR_HERWIG_RESULTS:-} ]]; then
  previous=$(cd "$FSR_HERWIG_RESULTS" && pwd)
  for model in angular_one dipole_one angular_full dipole_full; do
    [[ -s $previous/$model.yoda ]] || { echo "Missing $previous/$model.yoda" >&2; exit 1; }
  done
  samples=(pythia_one pythia_full)
fi
plots=${FSR_PLOTS_DIR:-$src/plots}
mkdir -p "$plots"
plots=$(cd "$plots" && pwd)
mkdir "$campaign"
cd "$campaign"
mkdir -p source logs work plugin results
if [[ -n $previous ]]; then
  cp "$previous"/{angular_one,dipole_one,angular_full,dipole_full}.yoda results/
fi
cp "$src"/*.in "$src"/{unweighted_events.lhe.gz,pythia.cmnd,pythia_shower.cc,shower_common.sh,EE_UUBAR_FSR.cc,EE_UUBAR_FSR.info,plot_rivet.py,plot_rivet.sh,rivet_common.sh,condor_worker.sh} source/
cat > worker.sub <<SUB
universe = vanilla
executable = $PWD/source/condor_worker.sh
arguments = \$(stage) \$(sample) \$(chunk)
environment = "FSR_ACTIVATE=$activate FSR_PLOTS_DIR=$plots"
# Both hosts mount /data6. Use Condor transfer for stdout/stderr only.
should_transfer_files = YES
transfer_executable = False
transfer_output_files = ""
requirements = (TARGET.FileSystemDomain == "tamsa1-ib0" || TARGET.FileSystemDomain == "tamsa2-ib0")
+SingularityImage = "$image"
+SingularityBind = "$bind"
request_cpus = 1
request_memory = \$(memory)
request_disk = 2GB
log = logs/events.log
output = logs/\$(stage)_\$(sample)_\$(chunk).out
error = logs/\$(stage)_\$(sample)_\$(chunk).err
queue
SUB
node() {
  echo "JOB $1 worker.sub"
  echo "VARS $1 stage=\"$2\" sample=\"$3\" chunk=\"$4\" memory=\"$5\""
  echo "RETRY $1 2"
}
cat > dagman.config <<'CONFIG'
DAGMAN_MAX_JOBS_SUBMITTED = 0
DAGMAN_MAX_JOBS_IDLE = 0
CONFIG
{
  echo "CONFIG dagman.config"
  node build build all all 4096
  if (( ! ${#hepmc_dirs[@]} )); then node build_pythia build_pythia all all 4096; fi
  node plot plot all all 4096
  for sample in "${samples[@]}"; do
    node "merge_$sample" merge "$sample" all 8192
    for i in {0..99}; do
      printf -v chunk '%03d' "$i"
      mkdir -p "hepmc/$chunk" "yoda/$chunk"
      id=${sample}_$chunk
      parents=build
      if (( ${#hepmc_dirs[@]} )); then
        input=
        for dir in "${hepmc_dirs[@]}"; do
          for suffix in hepmc hepmc.gz; do
            file=$dir/$chunk/$sample.$suffix
            if [[ -s $file ]]; then input=$file; break 2; fi
          done
        done
        [[ -n $input ]] || { echo "Missing HepMC for $id" >&2; exit 1; }
        ln -s "$input" "hepmc/$chunk/"
      else
        node "s_$id" shower "$sample" "$chunk" 2048
        if [[ $sample == pythia_* ]]; then echo "PARENT build_pythia CHILD s_$id"; fi
        parents="build s_$id"
      fi
      node "r_$id" rivet "$sample" "$chunk" 2048
      echo "PARENT $parents CHILD r_$id"
      echo "PARENT r_$id CHILD merge_$sample"
    done
    echo "PARENT merge_$sample CHILD plot"
  done
} > workflow.dag
if [[ ${FSR_PREPARE_ONLY:-0} == 1 ]]; then echo "Prepared $PWD/workflow.dag"; exit 0; fi
condor_submit_dag workflow.dag
echo "Campaign: $PWD"
