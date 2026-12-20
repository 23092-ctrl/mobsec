import 'package:flutter/material.dart';

import '../l10n.dart';
import '../ui/theme/ide_theme.dart';
import 'labs.dart';
import 'learning_path.dart';
import 'lessons.dart';
import 'path_ui.dart';
import 'progress.dart';
import 'ui.dart';

String _lang() => appLanguage.value == 'fr' ? 'fr' : 'en';

String _stageLabel(String s) => switch (s) {
      'beginner' => tr('Beginner', 'Débutant'),
      'developing' => tr('Developing', 'En progression'),
      'intermediate' => tr('Intermediate', 'Intermédiaire'),
      'advanced' => tr('Advanced', 'Avancé'),
      _ => tr('Professional', 'Professionnel'),
    };

/// The learning journey in four layers: foundations, mixed practice, specializations,
/// professional simulations. What is shown follows demonstrated readiness: a beginner sees the
/// foundations and what comes after, not a wall of specializations.
class RoadmapScreen extends StatelessWidget {
  const RoadmapScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Your roadmap', 'Ta feuille de route')), backgroundColor: Ide.panel),
      body: ListenableBuilder(
        listenable: Progress.instance,
        builder: (context, _) {
          final p = Progress.instance, path = p.path;
          if (path == null || path.layers.isEmpty) return const Center(child: CircularProgressIndicator());
          final e = p.evidence, now = DateTime.now(), lang = _lang();
          final found = path.layer('foundations')!, mixed = path.layer('mixed')!;
          final gaps = path.foundationGaps(e, now);
          final gate = path.gatePassed(e, now);
          final mixedSolved = mixed.units.expand((u) => path.byId[u]?.labs ?? const <String>[]).where(p.solvedAt.containsKey).length;
          final ready = [for (final s in path.specializations) if (path.specStatus(s, e, now).ready) s];
          final later = [for (final s in path.specializations) if (!path.specStatus(s, e, now).ready) s];
          Widget layer(int n, String title, String summary, String status, {required bool open, VoidCallback? onTap}) => Card(
                margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                child: ListTile(
                  leading: CircleAvatar(backgroundColor: open ? Ms.green : Ide.panel, child: Text('$n', style: TextStyle(color: open ? Colors.black : Ide.textMuted))),
                  title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('$summary\n$status', style: const TextStyle(fontSize: 12)),
                  isThreeLine: true,
                  onTap: onTap,
                ),
              );
          return ListView(padding: EdgeInsets.only(top: 8, bottom: 24 + MediaQuery.of(context).padding.bottom), children: [
            layer(1, found.title[lang]!, found.summary[lang]!,
                gaps.isEmpty
                    ? tr('Done: every foundation shown by a solved lab or the placement test.', 'Fait : chaque fondamental montré par un lab résolu ou le test de positionnement.')
                    : tr('${found.units.length - gaps.length}/${found.units.length} shown. Next: ${path.byId[gaps.first]?.title[lang]}', '${found.units.length - gaps.length}/${found.units.length} montrés. Ensuite : ${path.byId[gaps.first]?.title[lang]}'),
                open: true, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PathScreen()))),
            layer(2, mixed.title[lang]!, mixed.summary[lang]!,
                tr('$mixedSolved solved. ', '$mixedSolved résolus. ') +
                    (gaps.isEmpty
                        ? tr('Open: no category is given, you decide what applies.', 'Ouvert : aucune catégorie n\'est donnée, à toi de voir ce qui s\'applique.')
                        : tr('Recommended after the foundations (still open).', 'Conseillé après les fondamentaux (reste ouvert).')),
                open: gaps.isEmpty, onTap: () => _openUnits(context, [for (final u in mixed.units) ?path.byId[u]])),
            layer(3, path.layer('specializations')!.title[lang]!, path.layer('specializations')!.summary[lang]!,
                gate
                    ? tr('${ready.length} ready for you; ${later.length} need more foundations first.', '${ready.length} prêtes pour toi ; ${later.length} demandent d\'autres bases.')
                    : tr('Open after the foundations and one mixed challenge solved (or a placement test at intermediate level everywhere).',
                        'S\'ouvrent après les fondamentaux et un défi mixte résolu (ou un test de positionnement intermédiaire partout).'),
                open: gate),
            if (gate) ...[
              if (ready.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 4), child: Text(tr('READY FOR YOU', 'PRÊTES POUR TOI'), style: Ide.label)),
              for (final s in ready) _specTile(context, s, path, e, now),
              if (later.isNotEmpty)
                ExpansionTile(
                  title: Text(tr('Later: ${later.length} need more foundations', 'Plus tard : ${later.length} demandent d\'autres bases'), style: const TextStyle(fontSize: 14)),
                  children: [for (final s in later) _specTile(context, s, path, e, now)],
                ),
            ] else
              ExpansionTile(
                title: Text(tr('Preview the 23 specializations', 'Aperçu des 23 spécialisations'), style: const TextStyle(fontSize: 14)),
                subtitle: Text(tr('Each starts with a beginner lesson; you can look, the roadmap recommends them later.', 'Chacune commence par une leçon débutant ; tu peux regarder, la feuille de route les recommandera plus tard.'),
                    style: const TextStyle(fontSize: 12)),
                children: [for (final s in path.specializations) _specTile(context, s, path, e, now)],
              ),
            layer(4, path.layer('professional')!.title[lang]!, path.layer('professional')!.summary[lang]!,
                tr('Inside the specializations: their professional stage.', 'Dans les spécialisations : leur étape professionnelle.'), open: gate),
          ]);
        },
      ),
    );
  }

  Widget _specTile(BuildContext context, Specialization s, LearningPath path, Evidence e, DateTime now) {
    final st = path.specStatus(s, e, now), lang = _lang();
    final done = st.perStage.values.fold(0, (a, b) => a + b.$1), total = st.perStage.values.fold(0, (a, b) => a + b.$3);
    return ListTile(
      dense: true,
      leading: Icon(s.side == 'defensive' ? Icons.shield_outlined : Icons.travel_explore, color: st.ready ? Ms.green : Ide.textMuted),
      title: Text(s.name[lang]!),
      subtitle: Text(
          '${s.side == 'defensive' ? tr('defensive', 'défensif') : tr('offensive (authorised labs only)', 'offensif (labos autorisés seulement)')} · '
          '${st.current == null ? tr('all labs solved', 'tous les labs résolus') : _stageLabel(st.current!)} · $done/$total ${tr('labs', 'labs')}',
          style: const TextStyle(fontSize: 12)),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SpecializationScreen(spec: s))),
    );
  }

  void _openUnits(BuildContext context, List<Unit> units) {
    final lang = _lang(), p = Progress.instance, e = p.evidence;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
          for (final u in units) ...[
            Text(u.title[lang]!, style: const TextStyle(fontWeight: FontWeight.w700)),
            for (final id in u.lessons)
              if (lessons.where((l) => l.id == id).firstOrNull case final l?)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.menu_book_outlined),
                  title: Text(l.title[lang]!),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LessonScreen(lesson: l))),
                ),
            for (final id in u.labs)
              if (LabManager.instance.byId(id) case final lab?)
                ListTile(
                  dense: true,
                  leading: Icon(p.solvedAt.containsKey(id) ? Icons.flag : Icons.flag_outlined, color: p.solvedAt.containsKey(id) ? Ms.green : null),
                  title: Text(shownTitle(lab, lang)),
                  subtitle: Text(e.hidden(id) ? tr('Unguided: no category given', 'Libre : aucune catégorie donnée') : Ms.modeName(lab.mode)),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LabScreen(lab: lab))),
                ),
          ],
        ]),
      ),
    );
  }
}

/// One specialization: entry requirements, then its five stages with real lessons and labs.
/// Unsolved unguided cases are counted, never named (the specialization would give them away).
class SpecializationScreen extends StatelessWidget {
  final Specialization spec;
  const SpecializationScreen({super.key, required this.spec});

  @override
  Widget build(BuildContext context) {
    final lang = _lang(), p = Progress.instance, path = p.path!, e = p.evidence, now = DateTime.now();
    final st = path.specStatus(spec, e, now);
    const env = {
      'android': ('Android app', 'app Android'),
      'alpine': ('the app\'s Linux', 'le Linux de l\'app'),
      'emulator': ('an emulator', 'un émulateur'),
      'static': ('static files', 'fichiers statiques'),
      'synthetic': ('synthetic data', 'données synthétiques'),
      'isolated': ('an isolated lab (not in the app)', 'un labo isolé (hors de l\'app)'),
      'external': ('an optional authorised external lab', 'un labo externe autorisé, optionnel'),
    };
    return Scaffold(
      appBar: AppBar(title: Text(spec.name[lang]!), backgroundColor: Ide.panel),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + MediaQuery.of(context).padding.bottom), children: [
        Text(tr('Runs on: ', 'Se pratique sur : ') + spec.environments.map((x) => lang == 'fr' ? env[x]!.$2 : env[x]!.$1).join(', '),
            style: const TextStyle(color: Ide.textMuted, fontSize: 12)),
        if (spec.side == 'offensive')
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(tr('Offensive skills are practised only on MOBSEC\'s local labs or systems you are authorised to test.', 'Les compétences offensives se pratiquent seulement sur les labs locaux de MOBSEC ou des systèmes que tu es autorisé à tester.'),
                style: const TextStyle(color: Ide.warning, fontSize: 12)),
          ),
        const SizedBox(height: 8),
        Text(
            st.ready
                ? tr('Ready: your foundations and the entry units are shown.', 'Prête : tes fondamentaux et les unités d\'entrée sont montrés.')
                : tr('Before this: ', 'Avant celle-ci : ') +
                    [
                      if (!path.gatePassed(e, now)) tr('the foundations and one mixed challenge', 'les fondamentaux et un défi mixte'),
                      for (final id in st.missingEntry) path.byId[id]?.title[lang] ?? id,
                    ].join(', ') +
                    tr(' (you can still look and start).', ' (tu peux quand même regarder et commencer).'),
            style: TextStyle(color: st.ready ? Ms.green : Ide.textMuted)),
        for (final k in Specialization.stageIds)
          if (spec.stages[k] case final stage?) ...[
            const SizedBox(height: 14),
            Text('${_stageLabel(k).toUpperCase()}${st.current == k ? tr('  · you are here', '  · tu es ici') : ''}', style: Ide.label),
            if (!st.open.contains(k))
              Text(tr('Opens when the previous stage is behind you, or when you solve a lab here on your own.', 'S\'ouvre quand l\'étape précédente est derrière toi, ou quand tu résous seul un lab ici.'),
                  style: const TextStyle(color: Ide.textFaint, fontSize: 12)),
            for (final id in stage.lessons)
              if (lessons.where((l) => l.id == id).firstOrNull case final l?)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(p.lessons.contains(id) ? Icons.check_circle : Icons.menu_book_outlined, color: p.lessons.contains(id) ? Ms.green : null),
                  title: Text(l.title[lang]!),
                  subtitle: Text(tr('Lesson', 'Leçon')),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LessonScreen(lesson: l))),
                ),
            for (final id in stage.labs.where((id) => !e.hidden(id)))
              if (LabManager.instance.byId(id) case final lab?)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(p.solvedAt.containsKey(id) ? Icons.flag : Icons.flag_outlined, color: p.solvedAt.containsKey(id) ? Ms.green : null),
                  title: Text(lab.title(lang)),
                  subtitle: Text('${lab.simulation ? tr('Professional simulation', 'Simulation professionnelle') : Ms.modeName(lab.mode)} · ${tr('level', 'niveau')} ${lab.level}'),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LabScreen(lab: lab))),
                ),
            if (stage.labs.where(e.hidden).length case final n when n > 0)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.help_outline),
                title: Text(tr('$n unguided case(s)', '$n cas libre(s)')),
                subtitle: Text(tr('In the Labs tab; named after you solve them.', 'Dans l\'onglet Labs ; nommés après résolution.')),
              ),
            if (!stage.implemented || stage.planned.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('${tr('Planned', 'Prévu')}: ${stage.planned.isEmpty ? '—' : stage.planned}', style: const TextStyle(color: Ide.textFaint, fontSize: 12)),
              ),
          ],
      ]),
    );
  }
}
