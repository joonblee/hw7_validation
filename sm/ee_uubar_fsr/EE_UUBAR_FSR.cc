// Parton-level fixed-Born e+e- shower benchmark.
#include "Rivet/Analysis.hh"
#include "Rivet/Projections/FinalState.hh"
#include "fastjet/ClusterSequence.hh"
#include <algorithm>
#include <array>


namespace Rivet {

class EE_UUBAR_FSR : public Analysis {
public:
  RIVET_DEFAULT_ANALYSIS_CTOR(EE_UUBAR_FSR);

  void init() {

    declare(FinalState(), "FS");
    {
      book(_status, "first_status", 3, -0.5, 2.5);
      book(_pt, "first_g_pt", 50, 0, 101);
      book(_energy, "first_g_energy", 50, 0, 101);
      book(_dr, "first_mother_g_dr", 60, 0, 6);
      book(_z, "first_z_g", 50, 0, 1);
      book(_kt, "first_kt", 50, 0, 101);
    }
    for (size_t i = 0; i < fig9.size(); ++i) {
      if (i < 2) book(fig9[i], "fig9_"+to_str(i), 42, -6., 4.5);
      else book(fig9[i], "fig9_"+to_str(i), 36, -1., 8.);
    }
    book(_rp,"recoil_parton_pt",51,0.,102.);
    book(_rj,"recoil_jet_pt",51,0.,102.);
    book(_dp,"recoil_parton_dr",50,0.,5.);
    book(_dj,"recoil_jet_dr",50,0.,5.);
    book(_before,"recoil_before_pt",51,0.,102.);
    book(_jetpt, "ak4_pt", 51, 0, 102);
    book(_jeteta, "ak4_eta", 60, -6, 6);
    for (auto& s : _planes) {
      const string p = s.radius == 0.4 ? "ak4_" : "ak10_";
      book(s.jets, "TMP/" + p + "jets");
      book(s.plane, p + "plane", 36, -1., 8., 42, -6., 4.5);
      book(s.mult, p + "nprimary", 22, -0.5, 21.5);
      const size_t ndr = std::lower_bound(drEdges.begin(),drEdges.end(),s.radius) - drEdges.begin();
      s.vertical.resize(ndr);
      s.zSlice.resize(ndr);
      s.horizontal.resize(ktEdges.size()-1);
      s.angle.resize(zEdges.size()-1);
      for (size_t i = 0; i < ndr; ++i) {
        book(s.vertical[i], p+"lnkt_dr"+to_str(i), 42, -6., 4.5);
        book(s.zSlice[i], p+"z_dr"+to_str(i), 25, 0., 0.5000001);
      }
      for (size_t i = 0; i+1 < ktEdges.size(); ++i)
        book(s.horizontal[i], p+"lnangle_kt"+to_str(i), 36, -1., 8.);
      for (size_t i = 0; i+1 < zEdges.size(); ++i)
        book(s.angle[i], p+"dr_z"+to_str(i), s.radius == 0.4 ? 100 : 80, 0., s.radius == 0.4 ? 1. : 2.);
    }
  }

  void analyze(const Event& event) {
    vector<fastjet::PseudoJet> partons;
    for (const auto& p : apply<FinalState>(event,"FS").particles()) {
      if (!(p.abspid() <= 6 || p.pid() == 21)) continue;
      partons.emplace_back(p.px()/GeV,p.py()/GeV,p.pz()/GeV,p.E()/GeV);
    }
    firstEmission(event, partons.size());
    for (auto& s : _planes) {
      fastjet::ClusterSequence cs(partons, {fastjet::antikt_algorithm, s.radius});
      std::array<bool, 2> used = {{false,false}};
      for (const auto& jet : sorted_by_pt(cs.inclusive_jets())) {
        if (s.radius == 0.4) {
          _jetpt->fill(jet.pt());
          _jeteta->fill(jet.eta());
        }
        // Fixed Born axes are +/- x. Use the hardest jet in each hemisphere.
        const size_t side = jet.px() < 0;
        if (used[side]) continue;
        used[side] = true;
        s.jets->fill();
        decluster(s, jet.constituents());
      }
    }
  }

  void finalize() {
    if (sumOfWeights() == 0) return;
    for (auto h : {_jetpt,_jeteta}) scale(h, 1./sumOfWeights());
    for (auto h : {_rp,_rj,_dp,_dj,_before,_status,_pt,_energy,_dr,_z,_kt}) scale(h, 1./sumOfWeights());
    for (auto& s : _planes) {
      const double n = s.jets->sumW();
      if (n == 0) continue;
      if (s.radius == 0.4)
        for (size_t i = 0; i < fig9.size(); ++i)
          scale(fig9[i], 1./(n*log(fig9Hi[i]/fig9Lo[i])));
      scale(s.plane, 1./n);
      scale(s.mult, 1./n);
      for (const auto* group : {&s.vertical,&s.zSlice,&s.horizontal,&s.angle})
        for (auto h : *group) scale(h, 1./n);
    }
  }

private:
  struct Plane {
    explicit Plane(double r) : radius(r) {}
    double radius;
    CounterPtr jets;
    Histo2DPtr plane;
    Histo1DPtr mult;
    vector<Histo1DPtr> vertical, zSlice, horizontal, angle;
  };
  std::array<Plane,2> _planes = {{Plane(0.4),Plane(1.0)}};
  const vector<double> drEdges = {0,.02,.05,.1,.2,.3,.4,.5,.6,.7,.8,.9,1};
  const vector<double> ktEdges = {0,.5,1,2,3,5,10,15,20,30,50};
  const vector<double> zEdges = {0,.05,.1,.2,.3,.4,.5};
  Histo1DPtr _status,_pt,_energy,_dr,_z,_kt,_jetpt,_jeteta;
  Histo1DPtr _rp,_rj,_dp,_dj,_before;
  std::array<Histo1DPtr,4> fig9;
  const std::array<double,4> fig9Lo = {{.205,.039,1.09,8.03}};
  const std::array<double,4> fig9Hi = {{.287,.054,1.79,13.25}};

  void firstEmission(const Event& event, size_t nFinal) {
    if (nFinal == 2) { _status->fill(0); return; }
    // Follow each primary flavour line; independent lines lack a global time stamp.
    Particles born;
    for (const auto& p : event.allParticles()) {
      if (p.abspid() != 2) continue;
      const auto parents = p.parents();
      if (parents.size()==2 && parents[0].abspid()==11 && parents[1].abspid()==11)
        born.push_back(p);
    }
    Particle mother, gluon, quark, target;
    size_t matches = 0;
    if (born.size()==2) for (size_t i=0; i<2; ++i) {
      Particle m = born[i];
      auto children = m.children();
      while (children.size()==1 && children.front().pid()==m.pid()) {
        m = children.front();
        children = m.children();
      }
      if (children.size()!=2) continue;
      if (children[0].pid()==21) std::swap(children[0], children[1]);
      if (children[0].pid()!=m.pid() || children[1].pid()!=21) continue;
      ++matches;
      mother=m; quark=children[0]; gluon=children[1]; target=born[1-i];
    }
    if (matches != 1) { _status->fill(2); return; }
    Particle finalQ = target;
    while (!finalQ.children().empty()) {
      const auto same = finalQ.children(Cuts::pid == target.pid());
      if (same.size()!=1) break;
      finalQ = same.front();
    }
    vector<fastjet::PseudoJet> inputs;
    for (const auto& p : apply<FinalState>(event,"FS").particles()) {
      if (p.abspid()>6 && p.pid()!=21) continue;
      inputs.emplace_back(p.px()/GeV,p.py()/GeV,p.pz()/GeV,p.E()/GeV);
      inputs.back().set_user_index(p.genParticle()==finalQ.genParticle());
    }
    fastjet::ClusterSequence recoilJets(inputs,{fastjet::antikt_algorithm,0.4});
    for (const auto& jet : recoilJets.inclusive_jets()) for (const auto& c : jet.constituents()) {
      if (!c.user_index()) continue;
      _before->fill(target.pT()/GeV);
      _rp->fill(finalQ.pT()/GeV); _dp->fill(deltaR(target,finalQ));
      _rj->fill(jet.pt()); _dj->fill(deltaR(target.eta(),target.phi(),jet.eta(),jet.phi()));
    }
    const auto axis = mother.p3().unit();
    const double plusG = gluon.E() + axis.dot(gluon.p3());
    const double plusQ = quark.E() + axis.dot(quark.p3());
    _status->fill(1);
    _pt->fill(gluon.pT()/GeV);
    _energy->fill(gluon.E()/GeV);
    _dr->fill(deltaR(mother,gluon,PSEUDORAPIDITY));
    _z->fill(plusG/(plusQ + plusG));
    _kt->fill(axis.cross(gluon.p3()).mod()/GeV);
  }

  void decluster(Plane& s, const vector<fastjet::PseudoJet>& constituents) {
    fastjet::ClusterSequence ca(constituents, {fastjet::cambridge_algorithm,
                                               fastjet::JetDefinition::max_allowable_R});
    // Beam distance is irrelevant at this radius for the benchmark.
    const auto roots = ca.inclusive_jets();
    if (roots.size() != 1) throw Error("Expected a single C/A tree");
    auto jet = roots.front();
    fastjet::PseudoJet hard, soft;
    unsigned int n = 0;
    while (jet.has_parents(hard,soft)) {
      if (soft.pt() > hard.pt()) std::swap(hard,soft);
      jet = hard;
      const double dr = hard.delta_R(soft), kt = soft.pt()*dr;
      if (kt <= 0.) continue;
      ++n;
      const double x = log(s.radius/dr), y = log(kt);
      const double z = soft.pt()/(soft.pt()+hard.pt());
      s.plane->fill(x,y);
      if (s.radius == 0.4) {
        for (size_t i = 0; i < fig9.size(); ++i) {
          const double coordinate = i < 2 ? dr : kt;
          if (fig9Lo[i] <= coordinate && coordinate < fig9Hi[i])
            fig9[i]->fill(i < 2 ? y : x);
        }
      }
      const size_t a = slice(drEdges,dr), k = slice(ktEdges,kt);
      if (a < s.vertical.size()) {
        s.vertical[a]->fill(y); s.zSlice[a]->fill(z);
      }
      if (k < s.horizontal.size()) s.horizontal[k]->fill(x);
      const size_t iz = std::min(slice(zEdges,z),s.angle.size()-1);
      s.angle[iz]->fill(dr);
    }
    s.mult->fill(n);
  }

  static size_t slice(const vector<double>& edges, double v) {
    return std::upper_bound(edges.begin(),edges.end(),v)-edges.begin()-1;
  }
};
RIVET_DECLARE_PLUGIN(EE_UUBAR_FSR);
}
