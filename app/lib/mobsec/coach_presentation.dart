import 'lessons.dart';

/// How a coach answer is presented. Only an answer that passed every grounding check
/// (source "model") carries the MOBSEC-SLM label; anything else says where it comes from,
/// and a rejected or missing answer says so plainly.
class CoachView {
  /// "model", "documented", "app", "none" or "system".
  final String kind;
  final String label;

  /// Said before the text when the model's answer was not shown (null for a model answer).
  final String? notice;
  final String text;

  /// The lesson that covers the document shown, if one does.
  final Lesson? lesson;
  const CoachView(this.kind, this.label, this.notice, this.text, this.lesson);
}

/// The lesson that teaches what a knowledge-base document is about: the lesson whose commands
/// use that command or tool, or whose explanation names that concept.
Lesson? lessonFor(String? docId) {
  if (docId == null || !docId.contains(':')) return null;
  final kind = docId.split(':').first;
  final name = docId.substring(kind.length + 1).replaceAll('_', ' ').toLowerCase();
  if (name.isEmpty) return null;
  if (kind == 'cmd' || kind == 'tool') {
    for (final l in lessons) {
      if (l.commands['en']!.any((c) => c.$1.split(' ').first.toLowerCase() == name)) return l;
    }
    return null;
  }
  if (kind == 'concept') {
    final word = RegExp('(^|[^a-z])${RegExp.escape(name)}([^a-z]|\$)');
    for (final l in lessons) {
      if (word.hasMatch(l.title['en']!.toLowerCase()) || word.hasMatch(l.intro['en']!.toLowerCase())) return l;
    }
  }
  return null;
}

CoachView present({required String source, required String text, String? docId, required String lang}) {
  final fr = lang == 'fr';
  String t(String en, String f) => fr ? f : en;
  switch (source) {
    case 'model':
      return CoachView('model', 'MOBSEC-SLM', null, text, null);
    case 'documented':
      final lesson = lessonFor(docId);
      return CoachView(
        'documented',
        t('From the documentation', 'D\'après la documentation'),
        lesson != null
            ? t('I can\'t answer this with certainty yet. Here is the matching lesson.', 'Je ne sais pas encore répondre avec certitude. Voici la leçon correspondante.')
            : t('I can\'t answer this with certainty yet. Here is what the documentation says.', 'Je ne sais pas encore répondre avec certitude. Voici ce que dit la documentation.'),
        text,
        lesson,
      );
    case 'app':
      return CoachView('app', t('What the app checked', 'Ce que l\'application a vérifié'),
          t('I can\'t answer this with certainty yet. Here is what the app checked.', 'Je ne sais pas encore répondre avec certitude. Voici ce que l\'application a vérifié.'), text, null);
    case 'tutor': // docId = "kind:level/total" (core/slm-runtime/src/tutor.rs)
      final kind = (docId ?? 'hint:0/0').split(':').first;
      final lt = (docId ?? '').contains(':') ? docId!.split(':')[1] : '0/0';
      final level = lt.split('/').first, total = lt.split('/').last;
      final label = switch (kind) {
        'solution' => t('Solution · lab solved', 'Solution · lab résolu'),
        'solution_masked' => t('Method · flag hidden until you solve it', 'Méthode · drapeau caché tant que tu n\'as pas résolu'),
        'objective' => t('From the lab', 'D\'après le lab'),
        'flag_refused' => t('No flag · hint $level of $total', 'Pas de drapeau · indice $level sur $total'),
        _ => t('Hint $level of $total · written for this lab', 'Indice $level sur $total · écrit pour ce lab'),
      };
      return CoachView('tutor', label, null, text, null);
    case 'guard':
      return CoachView('guard', t('Safety rule', 'Règle de sécurité'), null, text, null);
    case 'path':
      return CoachView('path', t('Your learning path', 'Ton parcours'), null, text, null);
    case 'system':
      return CoachView('system', t('What the app did', 'Ce qu\'a fait l\'application'), null, text, null);
    default: // "none", or anything unexpected: never presented as the model's answer
      return CoachView(
        'none',
        t('Not in the local knowledge base', 'Absent de la base locale'),
        t('I can\'t answer this with certainty yet: the local knowledge base has nothing on this topic.',
            'Je ne sais pas encore répondre avec certitude : la base de connaissances locale ne contient rien sur ce sujet.'),
        '',
        null,
      );
  }
}
