#!/usr/bin/env bash
# Plot existing YODA files using the Python runtime associated with Rivet.
set -eo pipefail
here=$(cd "$(dirname "$0")" && pwd)

if [[ -n ${FSR_ACTIVATE:-} ]]; then
    source "$FSR_ACTIVATE"
elif ! command -v rivet >/dev/null 2>&1 &&
     [[ -r /data6/Users/joonblee/hw_singularity/bin/activate ]]; then
    source /data6/Users/joonblee/hw_singularity/bin/activate
fi

set -u
command -v rivet >/dev/null 2>&1 || {
    echo "Activate the Herwig/Rivet environment first, or set FSR_ACTIVATE." >&2
    exit 1
}

source "$here/rivet_common.sh"
exec python3 "$here/plot_rivet.py" "$@"
