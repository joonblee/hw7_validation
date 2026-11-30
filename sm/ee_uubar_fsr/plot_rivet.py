"""Plot nominal Rivet histograms. Run with the same Python/YODA as Rivet."""
import argparse
import os
from pathlib import Path
from shutil import copyfile
from tempfile import TemporaryDirectory

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.backends.backend_pdf import PdfPages
from matplotlib.patches import Patch
from matplotlib.colors import LogNorm
import numpy as np
import yoda

SAMPLES = {
    "angular_one": ("Angular · one", "#2367aa", "--"),
    "dipole_one": ("Dipole · one", "#c35222", "--"),
    "pythia_one": ("Pythia · one", "#148059", "--"),
    "angular_full": ("Angular · full", "#2367aa", "-"),
    "dipole_full": ("Dipole · full", "#c35222", "-"),
    "pythia_full": ("Pythia · full", "#148059", "-"),
}
DR = [0, .02, .05, .1, .2, .3, .4, .5, .6, .7, .8, .9, 1, 1.2, 1.6, 2, 2.4, 2.8, 3.2]
KT = [0, .5, 1, 2, 3, 5, 10, 15, 20, 30, 50]
Z = [0, .05, .1, .2, .3, .4, .5]
ANGLE = r"$\Delta R$"
LOGANGLE = r"$\ln(R/\Delta R)$"
LOGKT = r"$\ln(k_t/\mathrm{GeV})$"


def load(directory, herwig_only=False):
    have_pythia = any((directory / ("pythia_" + mode + ".yoda")).exists()
                      for mode in ("one", "full"))

    data = {}
    for sample in SAMPLES:
        if sample.startswith("pythia_") and (herwig_only or not have_pythia):
            continue
        objects = yoda.read(str(directory / (sample + ".yoda")))
        data[sample] = {k.rsplit("/", 1)[-1]: v for k, v in objects.items()
                        if k.startswith("/EE_UUBAR_FSR") and "[" not in k}
        data[sample]["_n_events"] = objects["/RAW/_EVTCOUNT"].numEntries()
        if "ak4_plane" not in data[sample]:
            raise ValueError("Missing nominal histograms for " + sample)
    reference = next(iter(data.values()))
    for sample in data.values():
        for key in ("ak4_plane", "ak4_z_dr0"):
            if not np.array_equal(sample[key].xEdges(), reference[key].xEdges()):
                raise ValueError("Mixed Lund binning: rerun Rivet for all samples with the same plugin")
    return data


def bin_density(b, volume):
    # Rivet 4 finalised estimates already contain differential densities.
    return b.val() if hasattr(b, "val") else b.sumW()/volume


def comparisons(data):
    for mode in ("one", "full"):
        for top, base, label, colour in [
            ("angular", "dipole", "Ang./Dip.", "#54416d"),
            ("pythia", "dipole", "Pythia/Dip.", "#148059"),
        ]:
            num, den = top + "_" + mode, base + "_" + mode
            if num in data and den in data:
                yield num, den, label + " · " + mode, colour


RATIO_RANGE = (0.0, 2.0)
MIN_RATIO_DENOMINATOR = 10
REBIN = {
    "first_g_pt": 2,
    "first_g_energy": 2,
    "first_mother_g_dr": 2,
    "first_z_g": 2,
    "first_z_q_energy": 2,
    "first_kt": 2,
    "recoil_before_pt": 2,
    "recoil_parton_pt": 2,
    "recoil_jet_pt": 2,
    "recoil_parton_dr": 2,
    "recoil_jet_dr": 2,
    "ak4_pt": 2,
    "ak4_eta": 2,
}


def rebin_density(hist, factor):
    edges = np.asarray(hist.xEdges())
    widths = np.diff(edges)
    values = np.asarray([bin_density(b, width)
                         for b, width in zip(hist.bins(), widths)])
    if factor <= 1:
        return edges, values, widths
    groups = [np.arange(start, min(start + factor, len(values)))
              for start in range(0, len(values), factor)]
    new_edges = np.asarray([edges[group[0]] for group in groups] + [edges[-1]])
    new_widths = np.diff(new_edges)
    rebinned = np.asarray([
        np.sum(values[group] * widths[group]) / new_widths[i]
        for i, group in enumerate(groups)
    ])
    return new_edges, rebinned, new_widths


def has_entries(hist):
    _, density, _ = rebin_density(hist, 1)
    return np.any(np.isfinite(density) & (density != 0))


def angular_bins(log_edges, radius):
    dr_edges = radius * np.exp(-log_edges[::-1])
    jacobian = np.diff(log_edges)[::-1] / np.diff(dr_edges)
    return dr_edges, jacobian


def occupied_upper_edge(edges, values, nominal_radius):
    occupied = np.flatnonzero(np.any(np.isfinite(values) & (values != 0), axis=0))
    last_edge = edges[occupied[-1] + 1] if occupied.size else edges[0]
    return min(edges[-1], max(nominal_radius, last_edge))


def overlays(pdf, data, heading, panels, ylabel):
    cols = min(3, len(panels))
    rows = (len(panels) + cols - 1) // cols
    fig, grid = plt.subplots(2*rows, cols, gridspec_kw={"height_ratios":[3,1]*rows}, figsize=(4.2*cols, 4*rows+0.8),
                             squeeze=False, constrained_layout=True)
    axes = list(grid[::2].flat)
    ratios = list(grid[1::2].flat)
    for ax, rx, (key, title, xlabel) in zip(axes, ratios, panels):
        densities = {}
        edges = None
        for sample in data:
            h = data[sample][key]
            factor = REBIN.get(key, 1)
            sample_edges, density, widths = rebin_density(h, factor)
            if "_lnangle_kt" in key or key in ("fig9_2", "fig9_3"):
                radius = 1.0 if key.startswith("ak10") else 0.4
                sample_edges, jacobian = angular_bins(sample_edges, radius)
                density = density[::-1] * jacobian
                widths = np.diff(sample_edges)
            if edges is not None and not np.array_equal(edges, sample_edges):
                raise ValueError(f"Mixed histogram binning for {key}: refill with the same Rivet plugin")
            edges = sample_edges
            densities[sample] = density
        finite = np.concatenate([d[np.isfinite(d)] for d in densities.values()])
        positive = finite[finite > 0]
        log_y = positive.size and (
            key.startswith(("recoil_parton_", "recoil_jet_")) or
            positive.max() >= 100 * positive.min()
        )
        if log_y:
            ax.set_yscale("log")
            headroom = max(1.2, (positive.max() / positive.min())**0.08)
            ax.set_ylim(positive.min() / 1.15, positive.max() * headroom)
        elif finite.size and np.any(finite != 0):
            ymin = min(0, finite.min())
            ymax = max(0, finite.max())
            margin = 0.12 * (ymax - ymin)
            ax.set_ylim(ymin - margin if ymin < 0 else 0, ymax + margin)
        else:
            ax.set_ylim(0, 1)
        for sample, density in densities.items():
            label, colour, style = SAMPLES[sample]
            shown = np.where(density > 0, density, np.nan) if log_y else density
            ax.stairs(shown, edges, color=colour, linestyle=style, label=label,
                      baseline=None if log_y else 0)
        rx.sharex(ax)
        ax.tick_params(labelbottom=False)
        ratio_min, ratio_max = (0, 4) if key == "ak4_pt" else RATIO_RANGE
        for num, den, label, colour in comparisons(data):
            values = ratio(densities[num], densities[den])
            denominator_counts = densities[den] * widths * data[den]["_n_events"]
            values[denominator_counts < MIN_RATIO_DENOMINATOR] = np.nan
            valid = values[np.isfinite(values)]
            if valid.size:
                ratio_min = min(ratio_min, 1.1 * valid.min())
                ratio_max = max(ratio_max, 1.1 * valid.max())
            rx.stairs(values, edges, linestyle=SAMPLES[num][2],
                      color=colour, baseline=None, label=label)
        ax.legend(frameon=False, fontsize=7)
        rx.legend(frameon=False, fontsize=6, loc="upper right", ncol=2)
        rx.axhline(1,color="gray",lw=.7)
        rx.set(xlabel=xlabel,ylabel="Ratio", ylim=(ratio_min, ratio_max))
        ax.set(ylabel=ylabel, title=title,
               xlim=panel_range(key, edges, list(densities.values())))
        if key in ("fig9_2", "fig9_3"):
            ax.set_ylabel(r"Density per jet per $\Delta R$ per $\ln k_t$")
    for ax in axes[len(panels):]+ratios[len(panels):]:
        ax.set_visible(False)
    fig.suptitle(heading)
    pdf.savefig(fig)
    plt.close(fig)


def panel_range(key, edges, densities):
    if "_z_dr" in key:
        return (0, 0.5)
    if "_dr_z" in key or "_lnangle_kt" in key or key in ("fig9_2", "fig9_3"):
        radius = 1.0 if key.startswith("ak10") else 0.4
        return (0, occupied_upper_edge(edges, np.asarray(densities), radius))
    return (edges[0], edges[-1])


def ratio(d, a):
    return np.divide(d,a,out=np.full(a.shape,np.nan),where=a!=0)


def plane_page(pdf, data, tag, radius):
    modes = [mode for mode in ("one", "full") if "angular_" + mode in data]
    ncols = len(data) // len(modes)
    fig = plt.figure(figsize=(4.8*ncols, 6.5*len(modes)), constrained_layout=True)
    grid = fig.add_gridspec(2*len(modes), ncols)
    maps = {}
    for sample in data:
        h = data[sample][tag + "_plane"]
        x, y = np.array(h.xEdges()), np.array(h.yEdges())
        density = [[bin_density(h.binAt(xx, yy), dx*dy)
                    for xx, dx in zip((x[1:]+x[:-1])/2, np.diff(x))]
                   for yy, dy in zip((y[1:]+y[:-1])/2, np.diff(y))]
        maps[sample] = np.asarray(density)
    xlim = (x[0], x[-1])
    positives = np.concatenate([m[m > 0] for m in maps.values()])
    norm = LogNorm(positives.min(), max(positives.max(), positives.min()*1.01)) if positives.size else None
    from matplotlib.colors import TwoSlopeNorm
    for row, mode in enumerate(modes):
        group = [k for k in data if k.endswith("_" + mode)]
        axes = []
        for col, sample in enumerate(group):
            ax = fig.add_subplot(grid[2*row, col])
            axes.append(ax)
            label = SAMPLES[sample][0]
            im = ax.pcolormesh(x, y, np.ma.masked_less_equal(maps[sample], 0),
                               rasterized=True, norm=norm, cmap="viridis")
            ax.legend(handles=[Patch(color="teal", label=label)], fontsize=8)
            ax.set(xlabel=LOGANGLE, ylabel=LOGKT, title=label, xlim=xlim, ylim=(y[0], y[-1]))
        fig.colorbar(im, ax=axes, label=r"$1/N_{\rm jet}\;d^2N/[d\ln(R/\Delta R)\,d\ln(k_t/\mathrm{GeV})]$")
        pairs = list(comparisons(group))
        lower = grid[2*row+1, :].subgridspec(1, len(pairs))
        for col, (num, den, label, colour) in enumerate(pairs):
            ax = fig.add_subplot(lower[0, col])
            r = ratio(maps[num], maps[den])
            denominator_counts = maps[den] * np.diff(x)[None, :] * np.diff(y)[:, None] * data[den]["_n_events"]
            r[denominator_counts < MIN_RATIO_DENOMINATOR] = np.nan
            im = ax.pcolormesh(x, y, np.ma.masked_invalid(r), cmap="coolwarm",
                               norm=TwoSlopeNorm(vmin=0, vcenter=1, vmax=2), rasterized=True)
            ax.set(xlabel=LOGANGLE, ylabel=LOGKT, title=label, xlim=xlim, ylim=(y[0], y[-1]))
            ax.legend(handles=[Patch(color=colour, label=label)], fontsize=8)
            fig.colorbar(im, ax=ax, extend="max")
    fig.suptitle(f"Primary Lund plane · parton jets · R = {radius:g}")
    pdf.savefig(fig)
    plt.close(fig)


def publish_pdf(source):
    plots = Path(os.environ.get("FSR_PLOTS_DIR",
        Path(__file__).resolve().parent / "plots"))
    plots.mkdir(parents=True, exist_ok=True)
    target = plots / source.name
    if source.resolve() != target.resolve():
        with TemporaryDirectory(dir=plots) as staging:
            staged = Path(staging) / target.name
            copyfile(source, staged)
            staged.replace(target)
    return target


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=Path("rivet_results"))
    parser.add_argument("--herwig-only", action="store_true")
    args = parser.parse_args()
    directory = args.directory
    data = load(directory, args.herwig_only)
    with PdfPages(directory / "shower_comparison.pdf") as pdf:
        all_data = data
        has_quark_z = ["first_z_q_energy" in sample for sample in data.values()]
        if any(has_quark_z) and not all(has_quark_z):
            raise ValueError("Mixed first-emission observables: refill all samples with the same plugin")
        z_panel = (("first_z_q_energy", "Daughter quark energy fraction",
                    r"$E_{q,\rm after}/E_{q,\rm before}$") if all(has_quark_z)
                   else ("first_z_g", "Gluon light-cone fraction (legacy)", r"$z_g$"))
        for modes in [("one",), ("full",), ("one","full")]:
            data = {k:v for k,v in all_data.items() if k.split("_")[-1] in modes}
            overlays(pdf, data, "First accepted emission · generator vertex", [
                ("first_g_pt", "Gluon transverse momentum", r"$p_{T,g}$ [GeV]"),
                ("first_g_energy", "Gluon energy", r"$E_g$ [GeV]"),
                ("first_mother_g_dr", "Mother–gluon separation", r"$\Delta R(q_{\rm before},g)$"),
                z_panel,
                ("first_kt", "Gluon transverse to emitter", r"$k_{\perp,g}$ [GeV]"),
                ("first_status", "0: Born   1: resolved   2: ambiguous", "Vertex classification"),
            ], "Density per input event")
            overlays(pdf,data,"Recoil relative to the Born spectator", [
                ("recoil_before_pt","Born spectator (parton and jet)",r"$p_T$ [GeV]"),
                ("recoil_parton_pt","Final spectator parton",r"$p_T$ [GeV]"),
                ("recoil_jet_pt","Final tagged AK4 jet",r"$p_T$ [GeV]"),
                ("recoil_parton_dr","Born to final parton",r"$\Delta R_{\eta\phi}$"),
                ("recoil_jet_dr","Born to final jet",r"$\Delta R_{\eta\phi}$"),
            ], "Density per input event")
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
                    ("lnkt_dr", DR, r"\Delta R", LOGKT),
                    ("z_dr", DR, r"\Delta R", r"$z$"),
                    ("lnangle_kt", KT, r"k_t/\mathrm{GeV}", ANGLE),
                    ("dr_z", Z, "z", r"$\Delta R$"),
                ]:
                    panels = []
                    for i, (lo, hi) in enumerate(zip(bounds, bounds[1:])):
                        key = f"{tag}_{suffix}{i}"
                        if not all(key in sample for sample in all_data.values()):
                            continue
                        if suffix in ("lnkt_dr", "z_dr") and lo >= radius:
                            if not any(has_entries(sample[key]) for sample in all_data.values()):
                                continue
                        panels.append((key, rf"${lo:g} \leq {var} < {hi:g}$", xlabel))
                    for start in range(0, len(panels), 9):
                        overlays(pdf, data, f"Primary Lund slices · R = {radius:g}",
                                 panels[start:start+9], "Splitting density per jet")
    print(publish_pdf(directory / "shower_comparison.pdf"))


if __name__ == "__main__":
    main()
