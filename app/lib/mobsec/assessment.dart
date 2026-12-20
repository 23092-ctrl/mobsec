import 'learning_path.dart';

/// Evaluation criteria, separate for guided labs and unguided cases.
///
/// Guided (and semi-guided) labs teach a known technique: the evidence is the final result, the
/// hints needed and the wrong flags (guessing).
///
/// Unguided cases measure whether the learner can recognise and solve an unfamiliar problem.
/// A correct flag is only one criterion. After the solve, five questions are answered before the
/// debrief is shown (so the debrief cannot give the answers away):
///   problem identification, choice of approach, tool selection, reasoning (why it works), and
///   explanation (the order of the steps).
/// Mixed investigations add connecting evidence: every checkpoint answered, with at most one
/// wrong answer per checkpoint. Multiple-choice questions are a proxy for reasoning and
/// explanation, not a free-text assessment: documented as such.
class Criterion {
  final String key;
  final bool? met; // null: not applicable, or not answered yet
  final Map<String, String> label;
  const Criterion(this.key, this.met, this.label);
}

const reflectionKeys = ['problem', 'approach', 'tool', 'why', 'explain'];

List<Criterion> guidedRubric(String lab, Evidence e) {
  final solved = e.solvedAt.containsKey(lab);
  return [
    Criterion('result', solved, const {'en': 'Correct final result', 'fr': 'Résultat final correct'}),
    Criterion('unaided', solved ? (e.hints[lab] ?? 0) == 0 : null, const {'en': 'Solved without hints', 'fr': 'Résolu sans indice'}),
    Criterion('no_guessing', solved ? (e.wrong[lab] ?? 0) < LearningPath.guessLimit : null,
        const {'en': 'No guessing (fewer than 3 wrong flags)', 'fr': 'Pas de devinette (moins de 3 mauvais drapeaux)'}),
  ];
}

List<Criterion> unguidedRubric(String lab, Evidence e, {int stages = 0}) {
  final solved = e.solvedAt.containsKey(lab);
  final r = e.reflections[lab];
  bool? q(String k) => r == null ? null : (r[k] ?? false);
  final unaided = (e.hints[lab] ?? 0) == 0;
  // Checkpoints (mixed investigations and professional simulations) measure connected evidence.
  final mixed = e.cases[lab] == true || (e.stageCount[lab] ?? 0) > 0;
  bool? connect;
  if (mixed) {
    final ok = e.stageOk[lab] ?? const <String>{};
    connect = ok.length >= stages && stages > 0 ? (e.stageWrong[lab] ?? 0) <= stages : (solved ? false : null);
  }
  return [
    Criterion('identify', r == null ? null : (q('problem')! && unaided),
        const {'en': 'Identified the problem on your own', 'fr': 'Problème identifié seul'}),
    Criterion('approach', q('approach'), const {'en': 'Chose a suitable approach', 'fr': 'Approche adaptée choisie'}),
    Criterion('tool', q('tool'), const {'en': 'Picked the right tool', 'fr': 'Bon outil choisi'}),
    Criterion('reasoning', q('why'), const {'en': 'Knew why the approach works', 'fr': 'Sait pourquoi l\'approche marche'}),
    if (mixed) Criterion('connect', connect, const {'en': 'Connected evidence across stages', 'fr': 'Preuves reliées entre les étapes'}),
    Criterion('result', solved, const {'en': 'Correct final result', 'fr': 'Résultat final correct'}),
    Criterion('explain', q('explain'), const {'en': 'Explained the solve in order', 'fr': 'Résolution expliquée dans l\'ordre'}),
    Criterion('no_guessing', solved ? (e.wrong[lab] ?? 0) < LearningPath.guessLimit : null,
        const {'en': 'No guessing (fewer than 3 wrong flags)', 'fr': 'Pas de devinette (moins de 3 mauvais drapeaux)'}),
  ];
}

/// An unguided solve counts as independent only when the learner also showed they recognised the
/// problem and can explain it: identification, reasoning, explanation, no guessing, connected
/// stages for a mixed case, and at least one of approach or tool. The flag alone never does.
bool caseDemonstrated(String lab, Evidence e, {int stages = 0}) {
  final c = {for (final x in unguidedRubric(lab, e, stages: stages)) x.key: x.met};
  bool yes(String k) => c[k] == true;
  return yes('result') &&
      yes('identify') &&
      yes('reasoning') &&
      yes('explain') &&
      yes('no_guessing') &&
      (yes('approach') || yes('tool')) &&
      (!c.containsKey('connect') || yes('connect'));
}
