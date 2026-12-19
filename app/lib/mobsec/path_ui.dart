import 'package:flutter/material.dart';

import '../l10n.dart';
import '../ui/theme/ide_theme.dart';
import 'labs.dart';
import 'learning_path.dart';
import 'lessons.dart';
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
            if (step != null && step.kind != 'done')
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(step.reason[lang] ?? '', style: const TextStyle(color: Ms.green)),
              ),
            for (final stage in path.stages) ...[
              Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 4), child: Text(stageName(stage).toUpperCase(), style: Ide.label)),
              for (final u in path.units.where((u) => u.stage == stage))
                Builder(builder: (context) {
                  final m = path.mastery(u, e, now);
                  final (icon, color, label) = masteryLook(m);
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
          for (final id in u.labs)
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
