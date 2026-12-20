import '../linuxenv/linux_env.dart';
import 'labs.dart';
import 'lessons.dart';
import 'progress.dart';
import 'toolbox.dart';

/// The facts the AI Trainer may state, as `key=value` lines for core/slm-runtime/src/trainer.rs.
/// Everything here is read from what the app recorded (progress, lab state, installed tools); the
/// trainer quotes it and never computes or changes it. An unsolved case contributes nothing that
/// would name its category (its skills stay out of weaknesses and demonstrated skills).
class TrainerContext {
  static String? _arch;

  static String _v(String s) => s.replaceAll('\r', '').replaceAll('\n', '\\n');

  /// Pure part, testable without the Linux environment.
  static String build({
    required Progress p,
    required String lang,
    Lab? lab,
    Set<String> installed = const {},
    String arch = '',
    String lastQuestion = '',
    List<String> lastRefs = const [],
    String memory = '',
    Lab? Function(String id)? labById,
  }) {
    final byId = labById ?? LabManager.instance.byId;
    final out = <String>['lang=$lang'];
    void put(String k, Object v) => out.add('$k=${_v('$v')}');

    // Progress, from the evidence the app keeps.
    final solved = p.solvedAt.keys.toList();
    put('progress_solved', solved.length);
    put('progress_independent', solved.where((id) => (p.hints[id] ?? 0) == 0 && (p.wrong[id] ?? 0) < 3).length);
    put('progress_lessons_read', p.lessons.length);
    put('lessons_read', p.lessons.join('|'));
    final step = p.nextStep();
    if (step != null && step.kind != 'done') {
      final l = step.labId == null ? null : byId(step.labId!);
      final title = l != null ? shownTitle(l, lang) : (lessons.where((x) => x.id == step.lessonId).firstOrNull?.title[lang] ?? step.labId ?? step.lessonId ?? '');
      put('progress_next', title);
      put('progress_next_reason', step.reason[lang] ?? '');
    }
    // Weaknesses: wrong flags, hint-assisted work, failed explanations and checkpoints, per skill.
    final weak = <String, (int, int, int, Set<String>)>{};
    final ids = {...p.wrong.keys, ...p.hints.keys, ...p.reflections.keys, ...p.stageWrong.keys};
    for (final id in ids) {
      final l = byId(id);
      if (l == null || concealed(l) || l.skills.isEmpty) continue;
      final skill = l.skills.first;
      final failedExpl = (p.reflections[id]?.values.where((v) => !v).length ?? 0) + (p.stageWrong[id] ?? 0);
      final (w, h, f, labs) = weak[skill] ?? (0, 0, 0, <String>{});
      weak[skill] = (w + (p.wrong[id] ?? 0), h + (p.hints[id] ?? 0), f + failedExpl, {...labs, id});
    }
    final ranked = weak.entries.where((e) => e.value.$1 + e.value.$2 + e.value.$3 > 0).toList()
      ..sort((a, b) => (b.value.$1 + b.value.$2 + b.value.$3).compareTo(a.value.$1 + a.value.$2 + a.value.$3));
    put('progress_weak', ranked.take(3).map((e) {
      final (w, h, f, labs) = e.value;
      final parts = [
        if (w > 0) lang == 'fr' ? '$w mauvais drapeau${w > 1 ? 'x' : ''}' : '$w wrong flag${w > 1 ? 's' : ''}',
        if (h > 0) lang == 'fr' ? '$h indice${h > 1 ? 's' : ''}' : '$h hint${h > 1 ? 's' : ''}',
        if (f > 0) lang == 'fr' ? '$f réponse${f > 1 ? 's' : ''} d\'explication fausse${f > 1 ? 's' : ''}' : '$f wrong explanation answer${f > 1 ? 's' : ''}',
      ];
      return lang == 'fr' ? '${e.key} : ${parts.join(', ')} sur ${labs.length} lab${labs.length > 1 ? 's' : ''}' : '${e.key}: ${parts.join(', ')} over ${labs.length} lab${labs.length > 1 ? 's' : ''}';
    }).join('|'));
    // Trend: independent solves among the 5 most recent solved labs, and among the 5 before.
    final bySolve = [...solved]..sort((a, b) => p.solvedAt[a]!.compareTo(p.solvedAt[b]!));
    bool independent(String id) => (p.hints[id] ?? 0) == 0 && (p.wrong[id] ?? 0) < 3;
    final recent = bySolve.reversed.take(5).toList(), earlier = bySolve.reversed.skip(5).take(5).toList();
    put('progress_trend', '${recent.where(independent).length}/${recent.length};${earlier.where(independent).length}/${earlier.length}');
    put('progress_demonstrated', p.skill.entries.where((e) => !e.value.uncertain && e.value.pKnown >= 0.85).map((e) => e.key).join('|'));

    // The open lab.
    if (lab != null) {
      final hidden = concealed(lab);
      final isSolved = p.solvedAt.containsKey(lab.id);
      put('lab', shownId(lab));
      put('lab_title', shownTitle(lab, lang));
      put('lab_mode', lab.mode);
      put('lab_concealed', hidden ? 'yes' : 'no');
      put('lab_solved', isSolved ? 'yes' : 'no');
      put('lab_hints', lab.hints(lang).join('\u001f'));
      put('lab_hints_used', p.hints[lab.id] ?? 0);
      put('lab_wrong', p.wrong[lab.id] ?? 0);
      put('lab_checkpoints', '${p.stageOk[lab.id]?.length ?? 0}/${lab.stages.length}');
      put('lab_objective', lab.isCase ? lab.brief(lang) : lab.objective(lang));
      put('lab_first_step', hidden ? '' : (lab.steps(lang).firstOrNull ?? ''));
      // The method only once the checker has accepted the flag.
      put('lab_solution', isSolved ? lab.solution(lang) : '');
    } else {
      put('lab', 'none');
    }
    put('tools_installed', installed.join('|'));
    put('arch', arch);
    put('last_question', lastQuestion);
    put('last_refs', lastRefs.join('|'));
    put('memory', memory);
    return out.join('\n');
  }

  /// The live context: the lab running or last opened, installed tools, the processor.
  static Future<String> current({required String lang, String lastQuestion = '', List<String> lastRefs = const [], String memory = ''}) async {
    final lm = LabManager.instance;
    final id = lm.running ?? lm.viewing;
    final lab = id == null ? null : lm.byId(id);
    Set<String> installed = {};
    try {
      installed = await Toolbox.instance.installed();
    } catch (_) {}
    if (_arch == null && LinuxEnv.instance.isReady) {
      try {
        final r = await LinuxEnv.instance.run('uname -m');
        final a = (r.stdout as String).trim();
        if (a.isNotEmpty) _arch = a;
      } catch (_) {}
    }
    return build(p: Progress.instance, lang: lang, lab: lab, installed: installed, arch: _arch ?? '', lastQuestion: lastQuestion, lastRefs: lastRefs, memory: memory);
  }
}
