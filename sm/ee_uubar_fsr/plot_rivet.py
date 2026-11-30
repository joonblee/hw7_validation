"""Plot nominal Rivet histograms. Run with the same Python/YODA as Rivet."""
import argparse
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.backends.backend_pdf import PdfPages
from matplotlib.colors import LogNorm
import numpy as np
import yoda

SAMPLES = {
    "angular_one": ("Angular · one", "#2367aa", "--"),
    "dipole_one": ("Dipole · one", "#c35222", "--"),
    "angular_full": ("Angular · full", "#2367aa", "-"),
    "dipole_full": ("Dipole · full", "#c35222", "-"),
}
DR = [0, .02, .05, .1, .2, .3, .4, .5, .6, .7, .8, .9, 1]
KT = [0, .5, 1, 2, 3, 5, 10, 15, 20, 30, 50]
Z = [0, .05, .1, .2, .3, .4, .5]
ANGLE = r"$\ln(R/\Delta R)$"
LOGKT = r"$\ln(k_t/\mathrm{GeV})$"


def load(directory):
    data = {}
    for sample in SAMPLES:
        objects = yoda.read(str(directory / (sample + ".yoda")))
        data[sample] = {k.rsplit("/", 1)[-1]: v for k, v in objects.items()
                        if k.startswith("/EE_UUBAR_FSR") and "[" not in k}
        if "ak4_plane" not in data[sample]:
            raise ValueError("Missing nominal histograms for " + sample)
    return data


def bin_density(b, volume):
    # Rivet 4 finalised estimates already contain differential densities.
    return b.val() if hasattr(b, "val") else b.sumW()/volume


def overlays(pdf, data, heading, panels, ylabel, one_only=False):
    cols = min(3, len(panels))
    rows = (len(panels) + cols - 1) // cols
    fig, grid = plt.subplots(rows, cols, figsize=(4.2*cols, 2.9*rows+0.8),
                             squeeze=False, layout="constrained")
    axes = list(grid.flat)
    for ax, (key, title, xlabel) in zip(axes, panels):
        for sample, (label, colour, style) in SAMPLES.items():
            if one_only and not sample.endswith("_one"):
                continue
            h = data[sample][key]
            edges = np.array(h.xEdges())
            density = [bin_density(b, w) for b, w in zip(h.bins(), np.diff(edges))]
            ax.stairs(density, edges, color=colour, linestyle=style, label=label)
        ax.set(xlabel=xlabel, ylabel=ylabel, title=title, ylim=(0, None))
    for ax in axes[len(panels):]:
        ax.set_visible(False)
    axes[0].legend(frameon=False, fontsize=8)
    fig.suptitle(heading)
    pdf.savefig(fig)
    plt.close(fig)


def plane_page(pdf, data, tag, radius):
    fig, axes = plt.subplots(2, 2, figsize=(10, 7), layout="constrained", sharex=True, sharey=True)
    maps = []
    for sample in SAMPLES:
        h = data[sample][tag + "_plane"]
        x, y = np.array(h.xEdges()), np.array(h.yEdges())
        density = [[bin_density(h.binAt(xx, yy), dx*dy)
                    for xx, dx in zip((x[1:]+x[:-1])/2, np.diff(x))]
                   for yy, dy in zip((y[1:]+y[:-1])/2, np.diff(y))]
        maps.append(np.array(density))
    positives = np.concatenate([m[m > 0] for m in maps])
    norm = LogNorm(positives.min(), max(positives.max(), positives.min()*1.01)) if positives.size else None
    for ax, m, (label, _, _) in zip(axes.flat, maps, SAMPLES.values()):
        im = ax.pcolormesh(x, y, np.ma.masked_less_equal(m, 0), norm=norm, cmap="viridis")
        ax.set(xlabel=ANGLE, ylabel=LOGKT, title=label)
    fig.colorbar(im, ax=axes, label=r"$1/N_{\rm jet}\;d^2N/(dx\,dy)$")
    fig.suptitle(f"Primary Lund plane · parton jets · R = {radius:g}")
    pdf.savefig(fig)
    plt.close(fig)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=Path("rivet_results"))
    directory = parser.parse_args().directory
    data = load(directory)
    with PdfPages(directory / "shower_comparison.pdf") as pdf:
        overlays(pdf, data, "First accepted emission · generator vertex", [
            ("first_g_pt", "Gluon transverse momentum", r"$p_{T,g}$ [GeV]"),
            ("first_g_energy", "Gluon energy", r"$E_g$ [GeV]"),
            ("first_mother_g_dr", "Mother–gluon separation", r"$\Delta R_{\eta\phi}(q_{\rm before},g)$"),
            ("first_z_g", "Gluon light-cone fraction", r"$z_g$"),
            ("first_kt", "Gluon transverse to emitter", r"$k_{\perp,g}$ [GeV]"),
            ("first_status", "0: Born   1: resolved   2: ambiguous", "Vertex classification"),
        ], "Density per input event", one_only=True)
        overlays(pdf, data, "Inclusive anti-$k_t$ jets · R = 0.4", [
            ("ak4_pt", "Jet transverse momentum", r"$p_T$ [GeV]"),
            ("ak4_eta", "Jet pseudorapidity", r"$\eta$"),
        ], "Jet density per input event")
        overlays(pdf, data, "AK4 primary Lund density · CMS Fig. 9 slice boundaries", [
            ("fig9_0", r"$0.205 \leq \Delta R < 0.287$", LOGKT),
            ("fig9_1", r"$0.039 \leq \Delta R < 0.054$", LOGKT),
            ("fig9_2", r"$1.09 \leq k_t/\mathrm{GeV} < 1.79$", ANGLE),
            ("fig9_3", r"$8.03 \leq k_t/\mathrm{GeV} < 13.25$", ANGLE),
        ], "Density per jet per log area")
        for tag, radius in [("ak4", .4), ("ak10", 1.)]:
            plane_page(pdf, data, tag, radius)
            overlays(pdf, data, f"Primary declusterings · R = {radius:g}", [
                (tag+"_nprimary", "Primary multiplicity", "Number of primary splittings"),
            ], "Fraction of jets")
            for suffix, bounds, var, xlabel in [
                ("lnkt_dr", [d for d in DR if d <= radius], r"\Delta R", LOGKT),
                ("z_dr", [d for d in DR if d <= radius], r"\Delta R", r"$z$"),
                ("lnangle_kt", KT, r"k_t/\mathrm{GeV}", ANGLE),
                ("dr_z", Z, "z", r"$\Delta R$"),
            ]:
                panels = [(f"{tag}_{suffix}{i}", f"${lo:g} \\leq {var} < {hi:g}$", xlabel)
                          for i,(lo,hi) in enumerate(zip(bounds,bounds[1:]))]
                overlays(pdf, data, f"Primary Lund slices · R = {radius:g}", panels,
                         "Splitting density per jet")
    print(directory / "shower_comparison.pdf")


if __name__ == "__main__":
    main()
