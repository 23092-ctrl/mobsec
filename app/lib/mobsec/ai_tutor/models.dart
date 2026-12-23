import 'dart:convert';

enum AiProviderFailureKind {
  config,
  auth,
  rateLimit,
  credit,
  model,
  contextLength,
  network,
  timeout,
  server,
  response,
  cancelled,
  unknown,
}

class AiTutorException implements Exception {
  final AiProviderFailureKind kind;
  final String message;

  /// The provider's own short error text (e.g. "Invalid API Key"), already sanitised; never contains a key.
  final String? providerDetail;

  const AiTutorException(this.kind, this.message, {this.providerDetail});

  /// Extracts `error.message` (OpenAI-compatible) or `error` (gateway) from an error body, removes anything
  /// that looks like a credential, and keeps it short.
  static String? detailFrom(String body) {
    String? raw;
    try {
      final d = jsonDecode(body);
      if (d is Map) {
        final e = d['error'];
        raw = e is Map ? (e['message'] ?? e['code'])?.toString() : e?.toString();
      }
    } catch (_) {
      raw = null;
    }
    if (raw == null || raw.trim().isEmpty) return null;
    var s = raw.replaceAll(RegExp(r'(gsk_|sk-|Bearer\s+)[A-Za-z0-9_\-.]+'), '[redacted]').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.length > 140) s = '${s.substring(0, 139)}…';
    return s;
  }

  @override
  String toString() => message;
}

class AiHttpResponse {
  final int statusCode;
  final String body;

  const AiHttpResponse(this.statusCode, this.body);
}

abstract class AiHttpClient {
  Future<AiHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required String body,
    required Duration timeout,
  });
}

class TutorExcerpt {
  final String id;
  final String title;
  final String section;
  final String text;

  const TutorExcerpt({required this.id, required this.title, required this.section, required this.text});

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'section': section, 'text': text};
}

class TutorPayload {
  final String question;
  final String lang;
  final String system;
  final String user;
  final List<TutorExcerpt> excerpts;
  final int charCount;

  /// 'answer' (lesson-bounded, button), 'explain' (one excerpt), or 'coach' (online AI is the main coach:
  /// lesson excerpts when they match, otherwise general cybersecurity knowledge).
  final String task;

  TutorPayload({
    required this.question,
    required this.system,
    required this.user,
    required this.excerpts,
    this.lang = 'en',
    this.task = 'answer',
  }) : charCount = system.length + user.length + excerpts.fold(0, (n, e) => n + e.text.length);

  List<String> get allowedRefs => [for (final e in excerpts) e.id];

  Map<String, dynamic> toJson() => {
    'question': question,
    'system': system,
    'user': user,
    'excerpts': [for (final e in excerpts) e.toJson()],
  };
}

class TutorAnswer {
  final String text;
  final List<String> refs;
  final bool uncertain;
  final Map<String, dynamic>? usage;

  const TutorAnswer({required this.text, required this.refs, required this.uncertain, this.usage});
}

class LocalTutorDecision {
  final String question;
  final String lang;
  final String kind;
  final String detail;
  final String guard;
  final List<Map<String, dynamic>> refs;

  const LocalTutorDecision({
    required this.question,
    required this.lang,
    required this.kind,
    required this.detail,
    required this.guard,
    required this.refs,
  });
}

enum AiTutorMode { automatic, hosted, byok, offline }

enum OnlineEligibilityReason {
  disabled,
  notConfigured,
  noKey,
  consentRequired,
  unsafeQuestion,
  protectedQuestion,
  activeChallenge,
  localAnswerAvailable,
  noLessonSource,
  payloadBlocked,
  ok,
}

class OnlineEligibility {
  final bool allowed;
  final OnlineEligibilityReason reason;
  final String? message;

  const OnlineEligibility(this.allowed, this.reason, [this.message]);
}

class OnlineTutorOutcome {
  final TutorAnswer? answer;
  final AiTutorException? error;

  const OnlineTutorOutcome.answer(this.answer) : error = null;
  const OnlineTutorOutcome.error(this.error) : answer = null;

  bool get ok => answer != null;
}

class PayloadBlocked implements Exception {
  final String message;

  const PayloadBlocked(this.message);

  @override
  String toString() => message;
}
