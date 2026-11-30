# Shared by the local driver and the HTCondor workers.
shower_samples=(angular_one dipole_one angular_full dipole_full pythia_one pythia_full)

shower_seed() {
    local sample=$1 chunk=$((10#$2)) i
    for i in "${!shower_samples[@]}"; do
        if [[ ${shower_samples[i]} == "$sample" ]]; then
            if (( i < 4 )); then echo $((41001 + 4 * chunk + i))
            else echo $((42001 + 2 * chunk + i - 4)); fi
            return
        fi
    done
    echo "Unknown shower sample: $sample" >&2
    return 2
}

build_pythia() {
    local src=$1 binary=$2
    local pyc hepc pyl hepl
    pyc=$(pythia8-config --cxxflags)
    hepc=$(HepMC3-config --cflags)
    pyl=$(pythia8-config --libs)
    hepl=$(HepMC3-config --libs)
    ${CXX:-c++} $pyc $hepc "$src/pythia_shower.cc" -o "$binary" $pyl $hepl
}

run_shower() {
    local src=$1 sample=$2 seed=$3 binary=$4 count=1000
    gzip -dc "$src/unweighted_events.lhe.gz" > born.lhe
    awk '/^[[:space:]]*<event([[:space:]>])/{n++} END{exit n!=1}' born.lhe ||
        { echo "Expected one LHE event" >&2; return 1; }
    if [[ $sample == pythia_* ]]; then
        # Repeat the complete event block, including any event weights, in one
        # LHE stream. PYTHIA initialises once and advances one RNG per chunk.
        awk -v n="$count" '
          /^[[:space:]]*<event([[:space:]>])/ {inside=1}
          inside {block=block $0 "\n"}
          !inside {print}
          /^[[:space:]]*<\/event>/ && inside {
              for (i=0; i<n; ++i) printf "%s", block
              inside=0; closed=1
          }
          END {if (!closed || inside) exit 1}
        ' born.lhe > repeated.lhe
        "$binary" "$src/pythia.cmnd" "$sample" repeated.lhe "$sample.hepmc" "$seed" "$count"
    else
        cp "$src/common.in" "$src/$sample.in" .
        Herwig read "$sample.in" > "$sample.read.log" 2>&1 || { cat "$sample.read.log" >&2; return 1; }
        Herwig run "$sample.run" -s "$seed"
    fi
    local actual
    actual=$(awk '$1=="E"{n++} END{print n+0}' "$sample.hepmc")
    [[ $actual == "$count" ]] || { echo "$sample wrote $actual of $count events" >&2; return 1; }
}
