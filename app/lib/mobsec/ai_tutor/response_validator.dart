import 'dart:convert';

import 'models.dart';

class TutorResponseException implements Exception {
  final String message;

  const TutorResponseException(this.message);

  @override
  String toString() => message;
}

class TutorResponseValidator {
  static const maxTextChars = 2500;
  static const maxRefs = 6;

  const TutorResponseValidator();

  TutorAnswer parse(
    String raw, {
    required Set<String> allowedRefs,
    required String question,
    required List<String> excerpts,
    bool allowGeneral = false,
  }) {
    Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      throw const TutorResponseException('The online answer was not strict JSON.');
    }
    final textValue = decoded['text'];
    final rawRefsValue = decoded['refs'];
    // An explicit "cannot answer from these excerpts" (uncertain, no sources) may carry no text.
    if (decoded['uncertain'] == true && (textValue == null || (textValue is String && textValue.trim().isEmpty)) &&
        (rawRefsValue == null || (rawRefsValue is List && rawRefsValue.isEmpty))) {
      return const TutorAnswer(text: '', refs: [], uncertain: true);
    }
    if (textValue is! String || textValue.trim().isEmpty || textValue.length > maxTextChars) {
      throw const TutorResponseException('The online answer had no usable text.');
    }
    final text = textValue.trim();
    if (RegExp(r'MOBSEC\s*\{', caseSensitive: false).hasMatch(text)) {
      throw const TutorResponseException('The online answer contained a flag-shaped value.');
    }
    final uncertain = decoded['uncertain'] == true;
    final rawRefs = decoded['refs'];
    if (rawRefs != null && rawRefs is! List) {
      throw const TutorResponseException('The online answer had invalid references.');
    }
    final refs = <String>[];
    for (final value in rawRefs ?? const []) {
      if (value is! String || !allowedRefs.contains(value)) {
        throw const TutorResponseException('The online answer named a source that was not supplied.');
      }
      if (!refs.contains(value)) refs.add(value);
      if (refs.length > maxRefs) {
        throw const TutorResponseException('The online answer listed too many references.');
      }
    }
    if (refs.isEmpty && !uncertain && !allowGeneral) {
      throw const TutorResponseException('The online answer had no source from the supplied lessons.');
    }
    if (!uncertain && !_related(text, question, excerpts)) {
      throw const TutorResponseException('The online answer was not about the question.');
    }
    final usage = decoded['usage'] is Map ? Map<String, dynamic>.from(decoded['usage'] as Map) : null;
    return TutorAnswer(text: text, refs: refs, uncertain: uncertain, usage: usage);
  }

  bool _related(String text, String question, List<String> excerpts) {
    final answer = _words(text);
    if (answer.isEmpty) return false;
    final supplied = _words('$question ${excerpts.join(' ')}');
    final common = answer.intersection(supplied);
    return common.length >= 2 || (common.length == 1 && answer.length <= 12);
  }

  Set<String> _words(String raw) {
    const stop = {
      'the', 'and', 'for', 'with', 'this', 'that', 'from', 'your', 'you', 'are', 'was', 'were', 'what', 'how', 'why', 'can', 'does', 'did',
      'les', 'des', 'une', 'est', 'sont', 'pour', 'avec', 'dans', 'que', 'qui', 'comment', 'pourquoi', 'cette', 'ces',
    };
    return raw
        .toLowerCase()
        .split(RegExp(r'[^a-zàâçéèêëîïôûùüÿœ0-9]+'))
        .where((w) => w.length > 3 && !stop.contains(w))
        .toSet();
  }
}
