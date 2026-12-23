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

/// The lesson a trainer source id names (`lesson:<id>#<section>`), if any.
Lesson? lessonOfRef(String? id) {
  if (id == null || !id.startsWith('lesson:')) return null;
  final lid = id.substring(7).split('#').first;
  return lessons.where((l) => l.id == lid).firstOrNull;
}

CoachView present({required String source, required String text, String? docId, required String lang, String? notice, List<Map<String, dynamic>> refs = const []}) {
  final fr = lang == 'fr';
  String t(String en, String f) => fr ? f : en;
  final detail = (docId ?? '').split(':').first;
  final ref = refs.isEmpty ? null : refs.first;
  switch (source) {
    // ---- the trainer pipeline (Batch 9) ----
    case 'lesson':
      return CoachView('lesson', t('Lesson: ${ref?['title'] ?? ''} · ${ref?['section'] ?? ''}', 'Leçon : ${ref?['title'] ?? ''} · ${ref?['section'] ?? ''}'), notice, text,
          lessonOfRef(ref?['id'] as String?));
    case 'reference':
      return CoachView('reference', t('Reference: ${ref?['title'] ?? ''}', 'Référence : ${ref?['title'] ?? ''}'), notice, text, lessonFor(ref?['id'] as String?));
    case 'uncertain':
      return CoachView('uncertain', t('Can\'t verify', 'Impossible à vérifier'), notice, text, null);
    case 'progress':
      return CoachView('progress', t('Your recorded progress', 'Ta progression enregistrée'), notice, text, null);
    case 'memory':
      return CoachView('memory', t('This conversation · kept on this device', 'Cette conversation · gardée sur cet appareil'), notice, text, null);
    case 'checker':
      return CoachView('checker', t('The checker decides', 'Le vérificateur décide'), notice, text, null);
    case 'integrity':
      return CoachView('integrity', t('Challenge rules', 'Règles du défi'), notice, text, null);
    case 'diagnosis':
      return CoachView('diagnosis', t('Environment check', 'Vérification de l\'environnement'), notice, text, null);
    case 'reasoning':
      final v = switch (detail) {
        'incorrect' => t('known flaw', 'défaut connu'),
        'partial' => t('partly supported', 'en partie appuyé'),
        'correct_with_limits' => t('holds, with limits', 'tient, avec des limites'),
        'possible_mistake' => t('possible common mistake', 'erreur fréquente possible'),
        'contradictory' => t('evidence contradicts the claim', 'la preuve contredit l\'affirmation'),
        'missing_evidence' => t('no evidence given', 'aucune preuve donnée'),
        'ambiguous' => t('claim unclear', 'affirmation peu claire'),
        'unguided_neutral' => t('no verdict in an unguided case', 'pas de verdict dans un cas non guidé'),
        _ => t('cannot judge', 'impossible à juger'),
      };
      return CoachView('reasoning', t('Reasoning check · $v', 'Vérification du raisonnement · $v'), notice, text, null);
    case 'tutor' when ['hint', 'hint_repeat', 'flag_refused', 'solution', 'solution_later', 'objective'].contains(detail) && (docId ?? '').contains('/'):
      final lt = docId!.split(':')[1];
      final level = lt.split('/').first, total = lt.split('/').last;
      final label = switch (detail) {
        'solution' => t('Solution · lab solved', 'Solution · lab résolu'),
        'solution_later' => t('Solution after you solve', 'Solution après résolution'),
        'objective' => t('From the lab', 'D\'après le lab'),
        'flag_refused' => t('No flag', 'Pas de drapeau'),
        _ => t('Hint $level of $total · written for this lab', 'Indice $level sur $total · écrit pour ce lab'),
      };
      return CoachView('tutor', label, notice, text, null);
    case 'app' when notice != null || detail == 'tool':
      return CoachView('app', t('What the app checked', 'Ce que l\'application a vérifié'), notice, text, null);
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
    case 'online':
      // docId starts with the provider ("hosted…" or "byok…"): name the real source.
      final hosted = detail.startsWith('hosted');
      return CoachView(
          'online',
          hosted ? t('Hosted AI (MOBSEC gateway) · not verified', 'IA hébergée (passerelle MOBSEC) · non vérifiée')
              : t('Online AI (your key) · not verified', 'IA en ligne (ta clé) · non vérifiée'),
          notice, text,
          refs.isEmpty ? null : lessonOfRef(refs.first['id'] as String?));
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
