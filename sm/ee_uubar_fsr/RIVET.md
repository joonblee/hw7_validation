# Rivet analysis of fixed-Born quark showers

Run in an environment with Rivet, FastJet, Python, YODA, NumPy and Matplotlib.

```bash
cd sm/ee_uubar_fsr
./run_rivet.sh
```

The script reads the four top-level HepMC files in `output/` and writes one nominal YODA analysis per sample and a multipage `shower_comparison.pdf` to `rivet_results/`. It accepts alternate input and results directories as positional arguments. To redraw the PDF, run `python3 plot_rivet.py rivet_results`.

## Generator-level first emission

Trace the two Born flavour lines through single-particle copies. Select the first quark-to-quark-gluon vertex if exactly one Born line branches. Read the daughter momenta at that vertex, before subsequent momentum reshuffling. The status histogram distinguishes a two-parton Born event (0), a resolved emitter line (1) and other or ambiguous records (2). Each distribution is divided by the sum of event weights, including no-emission events. Full showers with two branching Born lines have ambiguous inter-line ordering and enter status 2. First-emission and recoil spectra in full mode therefore describe the single-emitter subset per input event. Inclusive jets and Lund plots use all events.

The first gluon's beam-axis transverse momentum, energy and mother–gluon separation in pseudorapidity and azimuth use the collision CM frame. For these symmetric beams the initial colour dipole is also at rest in this frame. With unit vector **n** along the recorded mother three-momentum, the reported transverse momentum is |**p**g × **n**| and the gluon fraction is p⁺g/(p⁺g + p⁺q), where p⁺ = E + **n**·**p**. These are kinematic definitions reconstructed from the record. The internal Herwig evolution scale would require generator instrumentation.

## Jets and primary Lund plane

Cluster status-1 final quarks and gluons using longitudinally invariant anti-kT in the collision CM frame. Inclusive AK4 jet transverse momentum and pseudorapidity count every jet per event. For the Lund plane use the leading transverse-momentum jet in each populated Born hemisphere (sign of px), with no jet transverse-momentum threshold. Jets with no resolved splitting contribute to the jet denominator. R = 0.4 follows the AK4 analysis and R = 1.0 covers the requested wider-angle slices.

Recluster each jet's constituents into one Cambridge/Aachen tree with four-vector recombination. At each declustering follow the harder transverse-momentum branch. Use the rapidity–azimuth distance ΔR between the two daughters, kT = pT,soft × ΔR and z = pT,soft/(pT,soft + pT,hard). The plane displays the density per selected jet and per unit ln(R/ΔR) and ln(kT/GeV). The primary multiplicity counts all positive-kT splittings, including ones outside the displayed 2D window.

| Fixed slice coordinate | Bin edges | Plotted coordinate |
| --- | --- | --- |
| ΔR | 0, .02, .05, .1, .2, .3, .4, .5, .6, .7, .8, .9, 1 (up to R) | ln(kT/GeV) and z |
| kT [GeV] | 0, .5, 1, 2, 3, 5, 10, 15, 20, 30, 50 | ln(R/ΔR) |
| z | 0, .05, .1, .2, .3, .4, .5 | ΔR |

Each of these slice plots is integrated over the stated interval and differential in the plotted coordinate, per selected jet. Upper edges are exclusive except that z = 0.5 belongs to the last z bin. The dedicated Fig. 9 page additionally divides each slice by its finite logarithmic width, giving the average two-dimensional density. It uses the CMS slice boundaries and definitions for this 200 GeV parton-level benchmark. The CMS data use charged tracks in high-pT jets from pp collisions. [CMS primary Lund jet plane, Eq. (1) and Fig. 9](https://arxiv.org/abs/2312.16343)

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

The PDF shows one-emission, full-shower, and combined comparisons in that order. Each lower panel divides dipole by angular within the same shower mode. Dashed lines denote one emission and solid lines denote full showers. Undefined ratios are blank. Lund ratio maps use a common colour range from 0 to 2 with saturation above 2.

## HTCondor production

From this directory on the tamsa submit host run:

```bash
./submit_condor.sh
```

The script creates a timestamped campaign directory on shared storage, snapshots the input LHE, cards and analysis code, and submits a DAG. Supply a fresh directory name as the first argument to choose a different location. The default Singularity image, bind mount and activation script follow the repository's tamsa configuration. Override them with FSR_IMAGE, FSR_BIND and FSR_ACTIVATE as needed. FSR_PREPARE_ONLY=1 writes a DAG for later submission with `condor_submit_dag workflow.dag` from the campaign directory.

Each of 100 chunks (000–099) contains one 1,000-event HepMC per shower configuration. Seed = 41001 + 4 × chunk + configuration index, with indices 0–3 in the order angular_one, dipole_one, angular_full, dipole_full. Retries reproduce their original seed. A Rivet job follows each shower job and reuses the plugin built once for the campaign. Each model's merge job uses `rivet-merge -e` on its 100 YODAs, then reruns the analysis finalisation on pooled raw counters and histograms. Event counts are checked at the HepMC, YODA and merged-YODA stages.

The campaign retains `hepmc/NNN/MODE.hepmc`, `yoda/NNN/MODE.yoda`, four 100,000-event YODAs under `results/`, the final `results/shower_comparison.pdf` and Condor logs under `logs/`. To redraw from a completed campaign in the same Rivet environment, run `python3 plot_rivet.py /path/to/campaign/results`.
