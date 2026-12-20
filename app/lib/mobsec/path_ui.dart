import 'package:flutter/material.dart';

import '../l10n.dart';
import '../ui/theme/ide_theme.dart';
import 'labs.dart';
import 'learning_path.dart';
import 'lessons.dart';
import 'placement.dart';
import 'progress.dart';
import 'ui.dart';

String _lang() => appLanguage.value == 'fr' ? 'fr' : 'en';

/// How a mastery state reads, with its icon and colour.
(IconData, Color, String) masteryLook(Mastery m) => switch (m) {
      Mastery.mastered => (Icons.verified, Ms.green, tr('Mastered', 'Maîtrisé')),
      Mastery.independent => (Icons.check_circle_outline, Ms.green, tr('Solved on your own', 'Résolu seul')),
      Mastery.assisted => (Icons.support_outlined, Ide.info, tr('Solved with help', 'Résolu avec aide')),
      Mastery.practising => (Icons.pending_outlined, Ide.warning, tr('In progress', 'En cours')),
      Mastery.exposed => (Icons.menu_book_outlined, Ide.textMuted, tr('Lesson read', 'Leçon lue')),
      Mastery.reviewDue => (Icons.replay, Ide.warning, tr('Review due', 'À réviser')),
      Mastery.notStarted => (Icons.radio_button_unchecked, Ide.textFaint, tr('Not started', 'Pas commencé')),
    };

String stageName(String s) => switch (s) {
      'beginner' => tr('Beginner', 'Débutant'),
      'foundational' => tr('Foundations', 'Fondamentaux'),
      'intermediate' => tr('Intermediate', 'Intermédiaire'),
      'advanced' => tr('Advanced', 'Avancé'),
      _ => tr('Expert', 'Expert'),
    };

/// The whole path: units by stage, their state, why the next step was chosen.
class PathScreen extends StatelessWidget {
  const PathScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Your path', 'Ton parcours')), backgroundColor: Ide.panel),
      body: ListenableBuilder(
        listenable: Progress.instance,
        builder: (context, _) {
          final p = Progress.instance, path = p.path;
          if (path == null) return const Center(child: CircularProgressIndicator());
          final now = DateTime.now(), e = p.evidence, lang = _lang();
          final step = p.nextStep();
          final mastered = path.units.where((u) => path.mastery(u, e, now) == Mastery.mastered).length;
          return ListView(padding: EdgeInsets.only(bottom: 24 + MediaQuery.of(context).padding.bottom), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(tr('$mastered of ${path.units.length} units mastered. Mastery needs labs solved without hints; lessons alone never count.',
                  '$mastered unités maîtrisées sur ${path.units.length}. La maîtrise demande des labs résolus sans indice ; les leçons seules ne comptent pas.'),
                  style: const TextStyle(color: Ide.textMuted)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 16, 0),
              child: TextButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PlacementScreen())),
                icon: const Icon(Icons.quiz_outlined),
                label: Text(p.placement == null
                    ? tr('Take the placement test (about 5 minutes)', 'Passer le test de positionnement (environ 5 minutes)')
                    : tr('Retake the placement test (your labs and mastery are kept)', 'Repasser le test (tes labs et ta maîtrise sont conservés)')),
              ),
            ),
            if (step != null && step.kind != 'done')
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(step.reason[lang] ?? '', style: const TextStyle(color: Ms.green)),
              ),
            if (path.tracks.isNotEmpty) ...[
              Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 4), child: Text(tr('PROFESSIONAL TRACKS', 'PARCOURS PROFESSIONNELS'), style: Ide.label)),
              for (final t in path.tracks)
                Builder(builder: (context) {
                  final st = path.trackStatus(t, e, now);
                  final missing = st.missing.map((id) => path.byId[id]?.title[lang] ?? id).join(', ');
                  return ListTile(
                    leading: Icon(st.open ? Icons.shield_outlined : Icons.lock_outline, color: st.open ? Ms.green : Ide.textFaint),
                    title: Text('${t.title[lang]} · ${t.kind == 'defensive' ? tr('defensive', 'défensif') : t.kind}'),
                    subtitle: Text(
                        st.open
                            ? tr('Open · ${st.mastered}/${st.total} units mastered', 'Ouvert · ${st.mastered}/${st.total} unités maîtrisées')
                            : tr('Opens after: $missing (a solved lab each, or the placement test)', 'S\'ouvre après : $missing (un lab résolu chacun, ou le test de positionnement)'),
                        style: TextStyle(color: st.open ? Ide.textMuted : Ide.textFaint, fontSize: 12)),
                    onTap: () => _openTrack(context, t),
                  );
                }),
            ],
            for (final stage in path.stages) ...[
              Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 4), child: Text(stageName(stage).toUpperCase(), style: Ide.label)),
              for (final u in path.units.where((u) => u.stage == stage))
                Builder(builder: (context) {
                  final m = path.mastery(u, e, now);
                  var (icon, color, label) = masteryLook(m);
                  if (e.assessed.contains(u.id) && m.index < Mastery.assisted.index) {
                    (icon, color, label) = (Icons.fact_check_outlined, Ide.info, tr('Assessed by placement (not mastered)', 'Évalué au positionnement (pas maîtrisé)'));
                  }
                  final ready = path.ready(u, e, now);
                  return Semantics(
                    button: true,
                    label: '${u.title[lang]}, $label${ready ? '' : tr(', prerequisites first', ', prérequis d\'abord')}',
                    excludeSemantics: true,
                    onTap: () => _openUnit(context, u),
                    child: ListTile(
                      leading: Icon(ready ? icon : Icons.lock_outline, color: ready ? color : Ide.textFaint),
                      title: Text(u.title[lang]!),
                      subtitle: Text(ready ? label : tr('$label · prerequisites first (still open)', '$label · prérequis d\'abord (reste ouvert)'),
                          style: TextStyle(color: ready ? color : Ide.textFaint, fontSize: 12)),
                      trailing: step?.unitId == u.id ? const Icon(Icons.arrow_forward, color: Ms.green) : null,
                      onTap: () => _openUnit(context, u),
                    ),
                  );
                }),
            ],
          ]);
        },
      ),
    );
  }

  void _openTrack(BuildContext context, Track t) {
    final lang = _lang(), p = Progress.instance, path = p.path!, now = DateTime.now();
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
          Text(t.title[lang]!, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(t.summary[lang]!, style: const TextStyle(color: Ide.textMuted)),
          const SizedBox(height: 8),
          Text(tr('You will produce: ', 'Tu produiras : ') + t.deliverables[lang]!.join(' · '), style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 4),
          Text(tr('Environment: ', 'Environnement : ') + t.environment[lang]!, style: const TextStyle(fontSize: 12, color: Ide.textMuted)),
          for (final id in t.units)
            if (path.byId[id] case final u?)
              Builder(builder: (_) {
                final m = path.mastery(u, p.evidence, now);
                var (icon, color, label) = masteryLook(m);
                if (p.evidence.assessed.contains(u.id) && m.index < Mastery.assisted.index) {
                  (icon, color, label) = (Icons.fact_check_outlined, Ide.info, tr('Assessed by placement (not mastered)', 'Évalué au positionnement (pas maîtrisé)'));
                }
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(icon, color: color),
                  title: Text(u.title[lang]!),
                  subtitle: Text('${stageName(u.stage)} · $label', style: const TextStyle(fontSize: 12)),
                  onTap: () {
                    Navigator.pop(c);
                    _openUnit(context, u);
                  },
                );
              }),
        ]),
      ),
    );
  }

  void _openUnit(BuildContext context, Unit u) {
    final lang = _lang(), p = Progress.instance, path = p.path!;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
          Text(u.title[lang]!, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(u.objective[lang]!, style: const TextStyle(color: Ide.textMuted)),
          if (u.prerequisites.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(tr('Builds on: ', 'S\'appuie sur : ') + u.prerequisites.map((x) => path.byId[x]?.title[lang] ?? x).join(', '),
                style: const TextStyle(fontSize: 12, color: Ide.textMuted)),
          ],
          for (final id in u.lessons)
            if (lessons.where((l) => l.id == id).firstOrNull case final l?)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(p.lessons.contains(id) ? Icons.check_circle : Icons.menu_book_outlined, color: p.lessons.contains(id) ? Ms.green : Ide.textMuted),
                title: Text(l.title[lang]!),
                subtitle: Text(tr('Lesson', 'Leçon')),
                onTap: () {
                  Navigator.pop(c);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => LessonScreen(lesson: l)));
                },
              ),
          // Unsolved cases are not named here: the unit would give away their category.
          if (u.labs.where((id) => p.evidence.hidden(id)).length case final n when n > 0)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.help_outline, color: Ide.textMuted),
              title: Text(tr('$n unguided case(s) also count here', '$n cas libre(s) comptent aussi ici')),
              subtitle: Text(tr('Named after you solve them, to keep the investigation open.', 'Nommés après résolution, pour garder l\'enquête ouverte.')),
            ),
          for (final id in u.labs.where((id) => !p.evidence.hidden(id)))
            if (LabManager.instance.byId(id) case final lab?)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(p.solvedAt.containsKey(id) ? Icons.flag : Icons.flag_outlined, color: p.solvedAt.containsKey(id) ? Ms.green : Ide.textMuted),
                title: Text(lab.title(lang)),
                subtitle: Text(p.solvedAt.containsKey(id)
                    ? ((p.hints[id] ?? 0) > 0 ? tr('Solved with ${p.hints[id]} hint(s)', 'Résolu avec ${p.hints[id]} indice(s)') : tr('Solved on your own', 'Résolu seul'))
                    : tr('Lab · level ${lab.level}', 'Lab · niveau ${lab.level}')),
                onTap: () {
                  Navigator.pop(c);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => LabScreen(lab: lab)));
                },
              ),
        ]),
      ),
    );
  }
}

/// The placement test: one question at a time, "I don't know" always offered, then the result
/// with its reasons. Retaking replaces only the placement (never solved labs or mastery).
class PlacementScreen extends StatefulWidget {
  const PlacementScreen({super.key});
  @override
  State<PlacementScreen> createState() => _PlacementScreenState();
}

class _PlacementScreenState extends State<PlacementScreen> {
  final session = PlacementSession();
  PlacementResult? result;

  @override
  Widget build(BuildContext context) {
    final lang = _lang();
    final q = result == null ? session.next() : null;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Placement test', 'Test de positionnement')), backgroundColor: Ide.panel),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (q != null) ...[
            Text(tr('Question ${session.answers.length + 1} · up to 18 · about 5 minutes', 'Question ${session.answers.length + 1} · 18 au plus · environ 5 minutes'),
                style: const TextStyle(color: Ide.textMuted)),
            const SizedBox(height: 4),
            Text(tr('A wrong answer or "I don\'t know" ends that topic: guessing does not help.', 'Une mauvaise réponse ou « Je ne sais pas » arrête ce thème : deviner n\'aide pas.'),
                style: const TextStyle(color: Ide.textMuted, fontSize: 12)),
            const SizedBox(height: 16),
            Text(q.q[lang]!, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            for (var i = 0; i < q.options[lang]!.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, padding: const EdgeInsets.all(14)),
                  onPressed: () => _answer(q, i),
                  child: Text(q.options[lang]![i]),
                ),
              ),
            TextButton(onPressed: () => _answer(q, null), child: Text(tr('I don\'t know', 'Je ne sais pas'))),
          ] else if (result != null) ..._result(context, result!, lang),
        ]),
      ),
    );
  }

  Future<void> _answer(PlacementQuestion q, int? choice) async {
    session.answer(q, choice);
    if (session.next() == null) {
      final r = session.result(DateTime.now());
      await Progress.instance.savePlacement(r);
      setState(() => result = r);
    } else {
      setState(() {});
    }
  }

  List<Widget> _result(BuildContext context, PlacementResult r, String lang) {
    final s = placementSummary(r);
    final path = Progress.instance.path;
    String level(int n) => switch (n) {
          0 => tr('not yet', 'pas encore'),
          1 => tr('basics', 'bases'),
          2 => tr('intermediate', 'intermédiaire'),
          _ => tr('advanced', 'avancé'),
        };
    final gapLessons = <String>[];
    for (final d in s.gaps) {
      final u = path?.units.where((u) => u.domain == d && u.lessons.isNotEmpty).firstOrNull;
      final l = u == null ? null : lessons.where((x) => x.id == u.lessons.first).firstOrNull;
      if (l != null) gapLessons.add(l.title[lang]!);
    }
    return [
      Text(tr('Suggested entry: ${stageName(s.stage)}', 'Entrée conseillée : ${stageName(s.stage)}'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Ms.green)),
      const SizedBox(height: 8),
      Text(s.reason[lang]!),
      const SizedBox(height: 12),
      for (final d in placementDomains)
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: Icon((r.levels[d] ?? 0) >= 2 ? Icons.trending_up : ((r.levels[d] ?? 0) == 0 ? Icons.school_outlined : Icons.trending_flat),
              color: (r.levels[d] ?? 0) >= 2 ? Ms.green : Ide.textMuted),
          title: Text(d),
          trailing: Text(level(r.levels[d] ?? 0)),
        ),
      if (gapLessons.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(tr('Start with these lessons: ${gapLessons.join(', ')}', 'Commence par ces leçons : ${gapLessons.join(', ')}')),
      ],
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const PathScreen())),
        child: Text(tr('See my path', 'Voir mon parcours')),
      ),
    ];
  }
}
