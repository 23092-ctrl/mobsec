import 'lessons.dart';

/// The lessons as searchable sections for the AI Trainer (core/slm-runtime/src/trainer.rs), one
/// line per section: `id<TAB>section<TAB>level<TAB>builds<TAB>title<TAB>text<TAB>skill`. Sections: the
/// explanation, the objectives, each common mistake, the commands. Built from the lesson list
/// itself, so the trainer always searches exactly what the app shows, and the same lessons give
/// the same lines (deterministic). Pure Dart: tool/export_lessons.dart uses it for host tests.
String lessonSectionsTsv(String lang, [List<Lesson> list = lessons]) {
  String clean(String s) => s.replaceAll('\t', ' ').replaceAll('\r', '').replaceAll('\n', '\\n');
  final out = StringBuffer();
  for (final l in list) {
    final head = '${l.id}\t%s\t${l.level}\t${l.builds.join(',')}\t${clean(l.title[lang] ?? l.title['en']!)}';
    void row(String section, String text) {
      if (text.trim().isEmpty) return;
      out.writeln('${head.replaceFirst('%s', section)}\t${clean(text)}\t${l.skill}');
    }

    row('intro', l.intro[lang] ?? l.intro['en']!);
    final objectives = l.objectives[lang] ?? const <String>[];
    if (objectives.isNotEmpty) row('objectives', '${objectives.join('; ')}.');
    for (final m in l.mistakes[lang] ?? const <String>[]) {
      row('mistakes', m);
    }
    final cmds = l.commands[lang] ?? l.commands['en'] ?? const [];
    if (cmds.isNotEmpty) row('commands', cmds.map((c) => '${c.$1}: ${c.$2}.').join(' '));
  }
  return out.toString();
}
