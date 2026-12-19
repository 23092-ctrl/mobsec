import 'package:flutter/material.dart';

import '../l10n.dart';
import '../ui/theme/ide_theme.dart';
import 'assessment.dart';
import 'labs.dart';
import 'learning_path.dart';
import 'lessons.dart';
import 'progress.dart';
import 'ui.dart';

String _lang() => appLanguage.value == 'fr' ? 'fr' : 'en';

/// The lab a lesson's "Practise" button may open: never an unsolved case (that would name its
/// category); another lab of the same unit instead, or none.
Lab? practiseLab(String labId) {
  final lab = LabManager.instance.byId(labId);
  if (lab == null || !concealed(lab)) return lab;
  final unit = Progress.instance.path?.unitOfLab(labId);
  for (final id in unit?.labs ?? const <String>[]) {
    final other = LabManager.instance.byId(id);
    if (other != null && !concealed(other)) return other;
  }
  return null;
}

/// Checkpoints of a mixed investigation: each answer is checked offline (hashed, case-insensitive).
class CheckpointsCard extends StatefulWidget {
  final Lab lab;
  const CheckpointsCard({super.key, required this.lab});
  @override
  State<CheckpointsCard> createState() => _CheckpointsCardState();
}

class _CheckpointsCardState extends State<CheckpointsCard> {
  final ctrls = <String, TextEditingController>{};
  final notes = <String, String>{};

  @override
  void dispose() {
    for (final c in ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lab = widget.lab, lang = _lang();
    final ok = Progress.instance.stageOk[lab.id] ?? const <String>{};
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 16),
      Text(tr('CHECKPOINTS (${ok.length}/${lab.stages.length})', 'ÉTAPES DE CONTRÔLE (${ok.length}/${lab.stages.length})'), style: Ide.label),
      Text(tr('Each finding feeds the next. Answer them as you go; they count towards "connected evidence".',
          'Chaque constat nourrit le suivant. Réponds au fur et à mesure ; elles comptent pour « preuves reliées ».'),
          style: const TextStyle(color: Ide.textMuted, fontSize: 12)),
      for (final s in lab.stages) ...[
        const SizedBox(height: 10),
        Text((s['q'] as Map)[lang] as String),
        if (ok.contains(s['id']))
          Text(tr('✓ confirmed', '✓ confirmé'), style: const TextStyle(color: Ms.green))
        else
          Row(children: [
            Expanded(
              child: TextField(
                controller: ctrls.putIfAbsent(s['id'] as String, TextEditingController.new),
                decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () async {
                final c = ctrls[s['id']]!;
                if (c.text.trim().isEmpty) return;
                final right = lab.checkStage(s, c.text);
                await Progress.instance.checkpoint(lab.id, s['id'] as String, right);
                setState(() => notes[s['id'] as String] = right ? '' : tr('Not that. Check the evidence again.', 'Pas ça. Revois les preuves.'));
              },
              child: Text(tr('Check', 'Vérifier')),
            ),
          ]),
        if ((notes[s['id']] ?? '').isNotEmpty) Text(notes[s['id']]!, style: const TextStyle(color: Ide.warning, fontSize: 12)),
      ],
    ]);
  }
}

/// After an unguided solve: five questions, answered before the debrief is revealed.
class ReflectionScreen extends StatefulWidget {
  final Lab lab;
  const ReflectionScreen({super.key, required this.lab});
  @override
  State<ReflectionScreen> createState() => _ReflectionScreenState();
}

class _ReflectionScreenState extends State<ReflectionScreen> {
  final picked = <String, int>{};

  Future<void> _finish({bool skipped = false}) async {
    final lab = widget.lab;
    await Progress.instance.reflect(lab.id, {
      for (final q in lab.assess) q['key'] as String: !skipped && picked[q['key']] == q['answer'],
    });
    if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => DebriefScreen(lab: lab)));
  }

  @override
  Widget build(BuildContext context) {
    final lab = widget.lab, lang = _lang();
    final all = lab.assess.every((q) => picked.containsKey(q['key']));
    return Scaffold(
      backgroundColor: Ide.editor,
      appBar: AppBar(title: Text(tr('Before the debrief', 'Avant le bilan')), backgroundColor: Ide.panel),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(tr('You solved ${lab.code}. Show how you did it: these answers, not the flag alone, decide whether this counts as an independent solve. One try, then the debrief explains everything.',
            'Tu as résolu ${lab.code}. Montre comment : ces réponses, pas le drapeau seul, décident si c\'est une résolution autonome. Un seul essai, puis le bilan explique tout.'),
            style: const TextStyle(color: Ide.textMuted)),
        for (final q in lab.assess) ...[
          const SizedBox(height: 16),
          Text((q['q'] as Map)[lang] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
          RadioGroup<int>(
            groupValue: picked[q['key']],
            onChanged: (v) => setState(() => picked[q['key'] as String] = v!),
            child: Column(children: [
              for (var i = 0; i < ((q['options'] as Map)[lang] as List).length; i++)
                RadioListTile<int>(value: i, dense: true, contentPadding: EdgeInsets.zero, title: Text(((q['options'] as Map)[lang] as List)[i] as String)),
            ]),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(onPressed: all ? _finish : null, child: Text(tr('Submit and see the debrief', 'Valider et voir le bilan'))),
        TextButton(
          onPressed: () => _finish(skipped: true),
          child: Text(tr('Skip (the solve then counts as assisted)', 'Passer (la résolution compte alors comme aidée)')),
        ),
      ]),
    );
  }
}

/// The debrief, shown only after a solve: what the case was, why the method works, alternatives,
/// what the learner demonstrated and what to practise next.
class DebriefScreen extends StatelessWidget {
  final Lab lab;
  const DebriefScreen({super.key, required this.lab});

  @override
  Widget build(BuildContext context) {
    final lang = _lang(), p = Progress.instance, d = lab.debrief;
    List<String> list(String k) => (((d[k] as Map?)?[lang] as List?) ?? const []).cast<String>();
    final rubric = unguidedRubric(lab.id, p.evidence, stages: lab.stages.length);
    final why = lab.assess.where((q) => q['key'] == 'why').firstOrNull;
    final missed = rubric.where((c) => c.met == false).map((c) => c.key).toSet();
    // What to practise: the learning-path units of this case's domains, not yet mastered.
    final path = p.path;
    // The case's own unit first, then the other units of its domains, not yet mastered.
    final own = path?.unitOfLab(lab.id);
    final units = path == null
        ? const []
        : [
            for (final u in [?own, ...path.units.where((u) => u != own)])
              if (u == own || lab.domains.contains(u.skill) || lab.domains.contains(u.domain))
                if (path.mastery(u, p.evidence, DateTime.now()) != Mastery.mastered) u,
          ];
    return Scaffold(
      backgroundColor: Ide.editor,
      appBar: AppBar(title: Text(tr('Debrief', 'Bilan')), backgroundColor: Ide.panel),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('${lab.code} · ${lab.title(lang)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Ms.green)),
        const SizedBox(height: 4),
        Text(tr('Domains: ', 'Domaines : ') + lab.domains.join(', '), style: const TextStyle(color: Ide.textMuted)),
        _section(tr('CONCEPTS', 'CONCEPTS'), list('concepts')),
        _section(tr('TECHNIQUES, AND WHY THEY FIT', 'TECHNIQUES, ET POURQUOI ELLES CONVIENNENT'), [
          ...list('techniques'),
          if (why != null) ((why['options'] as Map)[lang] as List)[why['answer'] as int] as String,
        ]),
        _section(tr('THE METHOD', 'LA MÉTHODE'), [for (final (i, s) in list('steps').indexed) '${i + 1}. $s']),
        _section(tr('OTHER WAYS', 'AUTRES APPROCHES'), [((d['alternatives'] as Map?)?[lang] as String?) ?? '']),
        if (lab.solution(lang).isNotEmpty) _section(tr('FULL SOLUTION', 'SOLUTION COMPLÈTE'), [lab.solution(lang)]),
        const SizedBox(height: 16),
        Text(tr('WHAT YOU DEMONSTRATED', 'CE QUE TU AS MONTRÉ'), style: Ide.label),
        for (final c in rubric)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(c.met == true ? Icons.check_circle : (c.met == false ? Icons.cancel_outlined : Icons.remove),
                color: c.met == true ? Ms.green : (c.met == false ? Ide.warning : Ide.textMuted)),
            title: Text(c.label[lang]!),
          ),
        Text(
            caseDemonstrated(lab.id, p.evidence, stages: lab.stages.length)
                ? tr('This counts as an independent solve.', 'Cela compte comme une résolution autonome.')
                : tr('This counts as an assisted solve: the flag alone is not enough.', 'Cela compte comme une résolution aidée : le drapeau seul ne suffit pas.'),
            style: const TextStyle(fontWeight: FontWeight.w600)),
        if (missed.isNotEmpty && units.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(tr('TO PRACTISE', 'À TRAVAILLER'), style: Ide.label),
          for (final u in units.take(3))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.school_outlined),
              title: Text(u.title[lang]!),
              subtitle: Text([
                for (final id in u.lessons)
                  if (lessons.where((l) => l.id == id).firstOrNull case final l?) l.title[lang]!,
              ].join(', ')),
            ),
        ],
      ]),
    );
  }

  Widget _section(String title, List<String> lines) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Ide.label),
          for (final l in lines.where((x) => x.isNotEmpty)) Padding(padding: const EdgeInsets.only(top: 4), child: Text(l, style: const TextStyle(height: 1.4))),
        ]),
      );
}
