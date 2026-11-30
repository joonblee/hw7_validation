#!/usr/bin/env bash
# Usage: ./run_rivet.sh [HepMC directory] [results directory]
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
input=$(cd "${1:-$here/output}" && pwd)
mkdir -p "${2:-$here/rivet_results}"
results=$(cd "${2:-$here/rivet_results}" && pwd)
cd "$results"
rivet_bin=$(command -v rivet)
rivet_prefix=$(cd "$(dirname "$rivet_bin")/.." && pwd)
py38="$rivet_prefix/.pyenv/versions/3.8.10"
ffi7="$rivet_prefix/herwig_sandbox/usr/lib/x86_64-linux-gnu/libffi.so.7"
# The tamsa Herwig installation links Rivet to this Python runtime.
if [[ -x "$py38/bin/python" && -r "$py38/lib/libpython3.8.so.1.0" ]]; then
    export PATH="$py38/bin:$PATH"
    export LD_LIBRARY_PATH="$py38/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    if ! python -c 'import ctypes' 2>/dev/null && [[ -r "$ffi7" ]]; then
        export LD_PRELOAD="$ffi7${LD_PRELOAD:+:$LD_PRELOAD}"
    fi
fi
rivet_version=$(rivet --version)
prepare_hepmc() {
    python3 - "$1" "$2" <<'PY'
import gzip
from pathlib import Path
import re
import sys


def order_event(lines):
    records = {}
    parents = {}
    for line in lines:
        fields = line.split()
        if not fields or fields[0] not in ("P", "V"):
            continue
        ident = int(fields[1])
        records[ident] = fields
        if fields[0] == "P":
            parent = int(fields[2])
            parents[ident] = [parent] if parent else []
        else:
            incoming = re.search(r"\[([^\]]*)\]", line).group(1)
            parents[ident] = [int(p) for p in incoming.split(",") if p.strip()]

    seen = set()
    for ident in records:
        if any(parent not in seen for parent in parents[ident]):
            break
        seen.add(ident)
    else:
        return lines

    pending = dict(records)
    ordered = []
    seen.clear()
    while pending:
        ready = [ident for ident in pending if all(p in seen for p in parents[ident])]
        if not ready:
            raise ValueError("Unresolved HepMC particle or vertex reference")
        for ident in ready:
            del pending[ident]
            seen.add(ident)
            ordered.append(ident)

    particle_ids = {old: new for new, old in enumerate(
        (ident for ident in ordered if ident > 0), start=1)}
    output = []
    for line in lines:
        fields = line.split(maxsplit=2)
        if fields and fields[0] in ("P", "V"):
            continue
        if fields and fields[0] == "A" and int(fields[1]) > 0:
            line = f"A {particle_ids[int(fields[1])]} {fields[2]}"
        output.append(line)
    for ident in ordered:
        fields = records[ident]
        if ident > 0:
            fields[1] = str(particle_ids[ident])
            parent = int(fields[2])
            fields[2] = str(particle_ids.get(parent, parent))
            line = " ".join(fields)
        else:
            incoming = ",".join(str(particle_ids[p]) for p in parents[ident])
            line = re.sub(r"\[[^\]]*\]", f"[{incoming}]", " ".join(fields), count=1)
        output.append(line + "\n")
    return output


source, target = map(Path, sys.argv[1:])
opener = gzip.open if source.suffix == ".gz" else open
with opener(source, "rt") as reader, target.open("w") as writer:
    event = []
    asciiv3 = False
    for line in reader:
        if line.startswith("HepMC::Asciiv3-START_EVENT_LISTING"):
            asciiv3 = True
        if asciiv3 and line.startswith(("E ", "HepMC::Asciiv3-END_EVENT_LISTING")):
            if event:
                writer.writelines(order_event(event))
                event.clear()
            if line.startswith("HepMC::Asciiv3-END_EVENT_LISTING"):
                asciiv3 = False
        if asciiv3 and (event or line.startswith("E ")):
            event.append(line)
        else:
            writer.write(line)
    if event:
        writer.writelines(order_event(event))
PY
}
compatibility_dir=
if [[ "$rivet_version" == *"3.1.8"* ]]; then
    compatibility_dir=$(mktemp -d)
    trap 'rm -rf -- "$compatibility_dir"' EXIT
fi
export RIVET_ANALYSIS_PATH="$results:$here${RIVET_ANALYSIS_PATH:+:$RIVET_ANALYSIS_PATH}"
rivet-build RivetEE_UUBAR_FSR.so "$here/EE_UUBAR_FSR.cc"
for sample in angular_one dipole_one angular_full dipole_full; do
    file="$input/$sample.hepmc"
    if [[ ! -f "$file" && -f "$file.gz" ]]; then file="$file.gz"; fi
    [[ -s "$file" ]] || { echo "Missing $file" >&2; exit 1; }
    if [[ -n "$compatibility_dir" ]]; then
        prepared="$compatibility_dir/$sample.hepmc"
        prepare_hepmc "$file" "$prepared"
        file="$prepared"
    fi
    rivet -a "EE_UUBAR_FSR:MODE=${sample##*_}" -o "$sample.yoda" "$file"
done
python3 "$here/plot_rivet.py" "$results"
