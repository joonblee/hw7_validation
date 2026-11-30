// Fixed-Born QCD FSR, with the standard PYTHIA 8 SimpleTimeShower.
#include "Pythia8/Pythia.h"
#include "Pythia8Plugins/HepMC3.h"
#include "HepMC3/WriterAscii.h"
#include <algorithm>
#include <iostream>
#include <memory>
#include <stdexcept>
#include <string>

class OneEmission : public Pythia8::UserHooks {
public:
  bool canVetoFSREmission() override { return true; }

  bool doVetoFSREmission(int sizeOld, const Pythia8::Event& event, int, bool) override {
    // Both daughters of an accepted SimpleTimeShower branching have |status| 51.
    // The trial daughters start at sizeOld and are removed by PYTHIA on a veto.
    for (int i = 0; i < sizeOld; ++i)
      if (event[i].statusAbs() == 51) return true;
    return false;
  }
};

int main(int argc, char** argv) {
  if (argc != 7) {
    std::cerr << "Usage: pythia_shower CARD MODE EXPANDED.lhe OUTPUT.hepmc SEED EVENTS\n";
    return 2;
  }
  try {
    const std::string mode(argv[2]);
    const bool one = mode == "pythia_one";
    if (!one && mode != "pythia_full") throw std::runtime_error("Unknown shower mode");
    const int seed = std::stoi(argv[5]), count = std::stoi(argv[6]);
    if (seed < 1 || seed > 900000000 || count < 1) throw std::runtime_error("Invalid seed or count");

    Pythia8::Pythia pythia;
    if (!pythia.readFile(argv[1]) ||
        !pythia.readString(std::string("Beams:LHEF = ") + argv[3]) ||
        !pythia.readString("Random:seed = " + std::to_string(seed)))
      throw std::runtime_error("Invalid PYTHIA configuration");
    if (one) pythia.setUserHooksPtr(std::make_shared<OneEmission>());
    if (!pythia.init()) throw std::runtime_error("PYTHIA initialisation failed");

    HepMC3::Pythia8ToHepMC3 convert;
    HepMC3::WriterAscii output(argv[4]);
    int born = 0, maxFSR = 0;
    for (int i = 1; i <= count; ++i) {
      if (!pythia.next()) throw std::runtime_error("PYTHIA failed at event " + std::to_string(i));
      const int nFSR = pythia.info.nFSRinProc();
      int nPartons = 0;
      for (const auto& particle : pythia.event) {
        if (!particle.isFinal()) continue;
        if (!particle.isQuark() && !particle.isGluon())
          throw std::runtime_error("Unexpected non-QCD final state");
        ++nPartons;
      }
      if (nPartons != 2 + nFSR || (one && nFSR > 1))
        throw std::runtime_error("Inconsistent accepted FSR count at event " + std::to_string(i));
      if (i == 1)
        std::cout << "LHE SCALUP = " << pythia.info.scalup() << " GeV, Born system mass = "
                  << pythia.process[0].m() << " GeV\n";
      born += nFSR == 0;
      maxFSR = std::max(maxFSR, nFSR);
      HepMC3::GenEvent event;
      if (!convert.fill_next_event(pythia, &event, i))
        throw std::runtime_error("HepMC conversion failed");
      output.write_event(event);
      if (output.failed()) throw std::runtime_error("HepMC write failed");
    }
    output.close();
    if (output.failed()) throw std::runtime_error("HepMC close failed");
    std::cout << mode << " seed=" << seed << " events=" << count
              << " born_only=" << born << " max_accepted_FSR=" << maxFSR << '\n';
  } catch (const std::exception& error) {
    std::cerr << error.what() << '\n';
    return 1;
  }
}
