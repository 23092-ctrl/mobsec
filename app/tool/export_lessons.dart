// Writes the trainer's lesson sections (the same lines the app gives the core at start-up) for
// host evaluation: dart run tool/export_lessons.dart OUT_DIR
import 'dart:io';

import 'package:mobcode/mobsec/lesson_index.dart';

void main(List<String> args) {
  final dir = args.isEmpty ? '.' : args.first;
  for (final lang in ['en', 'fr']) {
    File('$dir/lessons_$lang.tsv').writeAsStringSync(lessonSectionsTsv(lang));
  }
}
