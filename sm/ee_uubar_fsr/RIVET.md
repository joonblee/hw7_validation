# Rivet analysis of fixed-Born quark showers

Run in an environment with Rivet, FastJet, Python, YODA, NumPy and Matplotlib.

```bash
cd sm/ee_uubar_fsr
./run_rivet.sh
```

The script reads the six top-level HepMC files in `output/` (or the archived four if both Pythia files are absent) and writes one nominal YODA analysis per sample and a multipage `shower_comparison.pdf` to `rivet_results/`. It accepts alternate input and results directories as positional arguments. To redraw an existing YODA set, run `./plot_rivet.sh rivet_results`. The wrapper loads the Python runtime and library paths associated with the active Rivet installation before running Matplotlib.

## Pythia 8 and Herwig dipole settings

From an activated installation with `pythia8-config`, `HepMC3-config` and a C++ compiler, run the two new local samples and then the six-way analysis:

```bash
./run_showers.sh pythia_one pythia_full
./run_rivet.sh
```

Each output contains 1,000 showers of the single tracked Born event. The driver duplicates the complete LHE event block in a temporary input and initialises Pythia once per seed. Both modes use the same `pythia.cmnd`. For `pythia_one`, a `UserHooks` veto checks the record *before* the current trial and vetoes every FSR trial following the first accepted branching. The driver checks the generator's accepted FSR count against the final parton multiplicity. Zero-emission events keep their weight.

| Quantity | Herwig dipole reference | Pythia 8.308 |
| --- | --- | --- |
| First upper bound for this Born point | The archived handler has `RestrictPhasespace=Yes`, `MaxPtIsMuF=No` and `HardScaleFactor=1`. The minimum outgoing transverse mass is 100 GeV. The massless final–final dipole bound is also 100 GeV. | `pTmaxMatch=1`, `pTmaxFudge=1` use the LHE production scale of 200 GeV. The local dipole trial also requires $p_{\perp,\mathrm{evol}}\le m_{u\bar u}/2=100$ GeV. |
| Final–final QCD cutoff | `FFLightKinematics` and `FFMassiveKinematics` both store 1.014259 GeV. | `TimeShower:pTmin=1.014259` GeV in Pythia's evolution variable. |
| Shower coupling | `NLOAlphaS` has input 0.118 at 91.188 GeV. The inspected final–final quark kernels use unit renormalisation-scale factor and `CMWScheme=No`. | `alphaSvalue=0.118`, `alphaSorder=2`, `alphaSuseCMW=off` and `renormMultFac=1` in `TimeShower`. |
| Radiation and recoil | QCD FSR, final–final dipole recoil. The Herwig configuration includes a constituent reshuffler. | Standard $p_\perp$-ordered Simple Shower, local recoil, QCD FSR only. MPI, ISR, QED and weak radiation, ME corrections, beam remnants, colour reconnection and the hadron level are off. |

For the first Pythia event, a temporary trace in `SimpleTimeShower::pTnext` gave `pTbegAll=200`, `dip.pTmax=200` and `sqrt(pT2begDip)=100` GeV for both dipole ends. The HepMC `alphaQCD` attribute (0.105532 in this sample) comes from the hard-event input. The shower uses the separate coupling settings above.

The Herwig values were checked against the tracked tamsa `output/run.NHNtpykS/dipole_one.run`, saved before the `OffShellInShower` fix. The present cards add the massless Born $u$ flavour to that list. The upper bound follows from the public Herwig source and the initial massless colour dipole in the uploaded HepMC. An internal first-trial trace of the exact tamsa build `e374bb88ef9c` was unavailable. The 100 GeV agreement applies to this central, back-to-back Born configuration. A different Born angle changes the Herwig transverse-mass limit. [Herwig hard-scale selection](https://github.com/hep-mirrors/herwig/blob/ec0e3abf38050b8a3d459218729407a1070309ca/Shower/Dipole/DipoleShowerHandler.cc#L469-L577) · [Herwig massless FF limit](https://github.com/hep-mirrors/herwig/blob/ec0e3abf38050b8a3d459218729407a1070309ca/Shower/Dipole/Kinematics/FFLightKinematics.cc#L37-L43) · [Pythia 8.308 trial limit](https://gitlab.com/Pythia8/releases/-/blob/pythia8308/src/SimpleTimeShower.cc#L2084-2087)

The generators retain their splitting kernels, definitions of the branching variables, phase-space constraints and recoil maps. Their running couplings can differ at low scales. For example, Herwig's stored charm and bottom thresholds are 1.25 and 4.2 GeV, while Pythia 8.308 uses 1.5 and 4.8 GeV in its shower coupling. The plotted first-emission and Lund transverse momenta are reconstructed observables. Neither is used to impose the generator cutoff. The shower settings define a comparison at common nominal scales, with residual model dependence in the spectra. [Pythia 8.308 coupling thresholds](https://gitlab.com/Pythia8/releases/-/blob/pythia8308/src/StandardModel.cc#L40-48)

A local test used the tracked LHE, Pythia 8.308, HepMC 3.2.7 and Rivet 3.1.11. With seeds 42001 and 42002, respectively, the one-emission sample contained 12 Born-only and 988 one-emission events. The full sample contained 13 Born-only events and reached 18 accepted emissions. As a separate same-seed check, the first event in both modes had identical first-branch daughter and recoiler four-momenta. Rivet classified 417 full events with a resolved first vertex and 570 as ambiguous using the same rule as for Herwig. All six 1,000-event samples entered the jet and Lund analysis.

## Generator-level first emission

Trace the two Born flavour lines through single-particle copies. Select the first quark-to-quark-gluon vertex if exactly one Born line branches. Read the daughter momenta at that vertex, before subsequent momentum reshuffling. The status histogram distinguishes a two-parton Born event (0), a resolved emitter line (1) and other or ambiguous records (2). Each distribution is divided by the sum of event weights, including no-emission events. Full showers with two branching Born lines have ambiguous inter-line ordering and enter status 2. First-emission and recoil spectra in full mode therefore describe the single-emitter subset per input event. Inclusive jets and Lund plots use all events.

The first gluon's beam-axis transverse momentum, energy and mother–gluon separation in pseudorapidity and azimuth use the collision CM frame. For these symmetric beams the initial colour dipole is also at rest in this frame. With unit vector **n** along the recorded mother three-momentum, the reported transverse momentum is |**p**g × **n**| and the quark energy fraction is the recorded daughter quark energy divided by the recorded mother quark energy in the collision CM frame. Older YODAs retain the original gluon light-cone observable and label. These are kinematic definitions reconstructed from the record. The internal Herwig evolution scale would require generator instrumentation.

## Jets and primary Lund plane

Cluster status-1 final quarks and gluons using longitudinally invariant anti-kT in the collision CM frame. Inclusive AK4 jet transverse momentum and pseudorapidity count every jet per event. For the Lund plane use the leading transverse-momentum jet in each populated Born hemisphere (sign of px), with no jet transverse-momentum threshold. Jets with no resolved splitting contribute to the jet denominator. R = 0.4 follows the AK4 analysis and R = 1.0 covers the requested wider-angle slices.

Recluster each jet's constituents into one Cambridge/Aachen tree with four-vector recombination. At each declustering follow the harder transverse-momentum branch. Use the rapidity–azimuth distance ΔR between the two daughters, kT = pT,soft × ΔR and z = pT,soft/(pT,soft + pT,hard). The two-dimensional plane displays the density per selected jet and per unit ln(R/ΔR) and ln(kT/GeV). One-dimensional angular distributions use ΔR, with a bin-width Jacobian applied to histograms stored in ln(R/ΔR). The primary multiplicity counts all positive-kT splittings, including ones outside the displayed 2D window.

| Fixed slice coordinate | Bin edges | Plotted coordinate |
| --- | --- | --- |
| ΔR | 0, .02, .05, .1, .2, .3, .4, .5, .6, .7, .8, .9, 1, 1.2, 1.6, 2, 2.4, 2.8, 3.2 | ln(kT/GeV) and z |
| kT [GeV] | 0, .5, 1, 2, 3, 5, 10, 15, 20, 30, 50 | ΔR |
| z | 0, .05, .1, .2, .3, .4, .5 | ΔR |

Each of these slice plots is integrated over the stated interval and differential in the plotted coordinate, per selected jet. Upper edges are exclusive. The softer-branch fraction has physical support up to 0.5. The dedicated Fig. 9 page additionally divides each slice by its finite logarithmic width, giving the average two-dimensional density. It uses the CMS slice boundaries and definitions for this 200 GeV parton-level benchmark. The CMS data use charged tracks in high-pT jets from pp collisions. [CMS primary Lund jet plane, Eq. (1) and Fig. 9](https://arxiv.org/abs/2312.16343)

## Cross-check at 200 GeV

Rivet 4.1.5 read 1,000 events in each top-level HepMC file at input commit `b4ff40a`. All emitted gluons in the two one-emission samples had an unambiguous vertex. The local reference used the earlier fixed 200 GeV Born event and Herwig 7.3.0 cards. The last column repeats Herwig 7.3.0 using the uploaded LHE and updated dipole mass setting. All runs use the benchmark seeds. Means of gluon observables are conditional on a resolved emission.

| Quantity | Uploaded | Earlier local setup | Local with uploaded LHE |
| --- | ---: | ---: | ---: |
| Angular one, Born-only events | 16 | 19 | 19 |
| Dipole one, Born-only events | 15 | 18 | 12 |
| Angular one, mean gluon energy [GeV] | 15.76 | 15.89 | 15.89 |
| Dipole one, mean gluon energy [GeV] | 30.59 | 30.62 | 32.14 |
| Angular full, mean primary multiplicity per selected AK4 jet | 0.977 | 0.972 | 0.972 |
| Dipole full, mean primary multiplicity per selected AK4 jet | 0.840 | 0.859 | 0.849 |

Integrating the AK4 plane over 0 ≤ ln(R/ΔR) < 8 and 0 ≤ ln(kT/GeV) < 4.5 gives 0.747 versus 0.764 splittings per jet for angular full and 0.756 versus 0.774 for dipole full (uploaded versus earlier setup). These are inclusive cross-checks. Sparse individual 2D bins have limited precision at this sample size.


## Recoil and comparison panels

The opposite Born quark defines the pre-shower recoil parton. At Born level its AK4 jet has the same momentum. Follow the same-flavour line to the final quark and identify its AK4 jet by constituent identity. Plot the final quark and jet transverse momenta and their pseudorapidity–azimuth displacements from the Born spectator. In full mode the displacement includes subsequent evolution. In the uploaded files the recoil was resolved for 984 angular and 985 dipole one-emission events, and 225 angular and 424 dipole full-shower events out of 1,000 per sample.

The angular axes of the one-dimensional Lund slices extend to the jet radius or to the last populated bin if the C/A declustering reaches farther. Lund angular slices outside the jet radius appear when they have entries. One-dimensional densities spanning at least two decades use log y, and the ratio panels use linear scales. Both the distribution and ratio panels set their y limits using the bins drawn across the compared samples.

The PDF shows one-emission, full-shower, and combined comparisons in that order. The lower panels show Herwig angular / Herwig dipole and, when available, Pythia / Herwig dipole within the same shower mode. Dashed lines denote one emission and solid lines denote full showers. Undefined ratios are blank. Lund ratio maps use a common colour range from 0 to 2 with saturation above 2.

## HTCondor production

From this directory on either tamsa1 or tamsa2, run:

```bash
./submit_condor.sh
```

To refill all six samples with the current Rivet booking from existing chunks, set `FSR_HEPMC_DIRS` to a colon-separated list of campaign `hepmc/` directories when running `./submit_condor.sh`. Each input is linked into the new campaign. The DAG rebuilds the plugin, analyses each chunk, merges the YODAs and plots the results.

To add only the two Pythia samples to four completed 100,000-event Herwig YODAs produced with the same LHE and analysis, point to the previous results directory:

```bash
FSR_HERWIG_RESULTS=/path/to/previous/campaign/results ./submit_condor.sh
```

This snapshots the four merged YODAs into the new campaign and submits 200 Pythia shower jobs. The plot job checks for 100,000 input events in each of the six YODAs. With no previous results supplied the DAG generates 600 chunks across all six models.

The script creates a timestamped campaign directory on shared storage, snapshots the input LHE, cards and analysis code, and submits a DAG. Supply a fresh directory name as the first argument to choose a different location. The default Singularity image, bind mount and activation script follow the repository's tamsa configuration. Override them with FSR_IMAGE, FSR_BIND and FSR_ACTIVATE as needed. FSR_PREPARE_ONLY=1 writes a DAG for later submission with `condor_submit_dag workflow.dag` from the campaign directory.

All worker stages, including Herwig and Pythia shower generation, are eligible on slots whose advertised `FileSystemDomain` is `tamsa1-ib0` or `tamsa2-ib0`. The `Machine` attribute contains individual worker hostnames such as `node-w10.localdomain`, so it is not used to identify the submit host. Both execute hosts must be visible to the submit host's pool and mount the campaign at the same absolute path under `/data6`. Each worker runs its campaign's shared executable and writes HepMC, YODA and plots directly to that campaign. To see the available hosts from either submit host, run `condor_status -af Machine FileSystemDomain | sort -u`. Newly prepared campaigns pick up this policy.

Each of 100 chunks (000–099) contains one 1,000-event HepMC per shower configuration. Herwig seed = 41001 + 4 × chunk + configuration index, with indices 0–3 in the order angular_one, dipole_one, angular_full, dipole_full. Pythia uses 42001 + 2 × chunk for one emission and 42002 + 2 × chunk for the full shower. Retries reproduce their original seed. The Pythia executable is compiled once per campaign before its shower jobs. A Rivet job follows each shower job and reuses the plugin built once for the campaign. Each model's merge job uses `rivet-merge -e` on its 100 YODAs, then reruns the analysis finalisation on pooled raw counters and histograms. Event counts are checked at the HepMC, YODA and merged-YODA stages.

The campaign retains `hepmc/NNN/MODE.hepmc`, `yoda/NNN/MODE.yoda`, six 100,000-event YODAs under `results/`, the final `results/shower_comparison.pdf` and Condor logs under `logs/`. To redraw from a completed campaign, run `./plot_rivet.sh /path/to/campaign/results`. Both rendering paths also copy the PDF to `sm/ee_uubar_fsr/plots/` by default. Set `FSR_PLOTS_DIR` to override that destination.
