import 'dart:convert';
import 'dart:io';

/// What the AI Trainer remembers of the conversation (Batch 10), kept apart from the recorded
/// progress (progress.json) and from what is derived from it (computed per question, never stored).
///
/// Bounded and minimal: at most [maxTurns] turns, dropped after [maxAge]; each keeps the topic the
/// learner asked about (redacted, at most 160 characters; a pasted log or file is never kept, only
/// "pasted text" and the source that answered it), the kind of answer, its source ids and, for a
/// reasoning check, the verdict. Integrity, checker, hint, progress and memory turns are not kept.
/// The trainer core treats every remembered field as data, never as an instruction.
class TrainerMemory {
  TrainerMemory({this.file});

  static const maxTurns = 8;
  static const maxAge = Duration(days: 7);
  static const _kept = {'lesson', 'reference', 'reasoning', 'diagnosis'};

  final File? file;
  final turns = <MemoryTurn>[];

  /// The last explained topic and its sources, for "explain it differently" and "explain that again".
  String lastQuestion = '';
  List<String> lastRefs = [];

  /// Secrets and values that must never be kept: flags, passwords, keys, tokens, e-mail addresses.
  static String redact(String s) {
    var out = s.replaceAll(RegExp(r'MOBSEC\{[^}]*\}'), 'MOBSEC{…}');
    out = out.replaceAll(RegExp(r'-----BEGIN[^-]*PRIVATE KEY-----[\s\S]*?(-----END[^-]*PRIVATE KEY-----|$)'), '[private key]');
    out = out.replaceAllMapped(RegExp(r'(password|passwd|pwd|mot de passe|secret|token|api[_-]?key|clé|cle)(\s*[:=]\s*|\s+is\s+|\s+est\s+)(\S+)', caseSensitive: false), (m) => '${m[1]}${m[2]}[redacted]');
    out = out.replaceAll(RegExp(r'\b(AKIA|ASIA)[0-9A-Z]{16}\b'), '[key]');
    out = out.replaceAll(RegExp(r'\bgh[pousr]_[A-Za-z0-9]{20,}\b'), '[token]');
    out = out.replaceAll(RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+'), '[email]');
    out = out.replaceAll(RegExp(r'\b[A-Za-z0-9+/_-]{32,}={0,2}'), '[long value]');
    return out;
  }

  /// The topic to keep for a question: a short question as written (redacted), a paste only as
  /// "pasted text" with the title of the source that answered it.
  static String topicOf(String question, String sourceTitle) {
    final q = question.trim();
    final pasted = q.contains('\n') || q.length > 200;
    if (pasted) return sourceTitle.isEmpty ? '(pasted text)' : '(pasted text) $sourceTitle';
    final r = redact(q).replaceAll(RegExp('[\u001e\u001f|\r\n]'), ' ');
    return r.length > 160 ? '${r.substring(0, 159)}…' : r;
  }

  /// Records one answered question, if its kind is worth remembering.
  void record({required String question, required Map<String, dynamic> answer, required String lab, DateTime? now}) {
    final kind = answer['kind'] as String? ?? '';
    final detail = answer['detail'] as String? ?? '';
    final refs = ((answer['refs'] as List?) ?? const []).cast<Map<String, dynamic>>();
    if (kind == 'memory' && detail == 'forget') {
      clear();
      return;
    }
    // A repetition or another source for the same topic is not a new topic.
    if (!_kept.contains(kind) || detail == 'again' || detail == 'alternative') {
      if (detail == 'alternative') lastRefs = [...lastRefs, ...refs.map((e) => e['id'] as String)];
      return;
    }
    final ids = refs.map((e) => e['id'] as String).where((id) => id != 'bank').take(4).toList();
    final title = refs.isEmpty ? '' : (refs.first['title'] as String? ?? '');
    turns.add(MemoryTurn(at: now ?? DateTime.now(), lab: lab, kind: kind, detail: detail, topic: topicOf(question, title), refs: ids));
    while (turns.length > maxTurns) {
      turns.removeAt(0);
    }
    if (kind == 'lesson' || kind == 'reference') {
      lastQuestion = topicOf(question, title);
      lastRefs = ids;
    }
  }

  void clear() {
    turns.clear();
    lastQuestion = '';
    lastRefs = [];
  }

  /// The `memory` value of the trainer context: turns separated by U+001E, fields by U+001F.
  String toCtx({DateTime? now}) {
    final t = now ?? DateTime.now();
    return turns
        .where((m) => t.difference(m.at) <= maxAge)
        .map((m) => [t.difference(m.at).inMinutes, m.lab, m.kind, m.detail, m.topic, m.refs.join(',')].join('\u001f'))
        .join('\u001e');
  }

  Map<String, dynamic> toJson() => {
        'version': 1,
        'last_question': lastQuestion,
        'last_refs': lastRefs,
        'turns': [for (final m in turns) m.toJson()],
      };

  void fromJson(Map<String, dynamic> j, {DateTime? now}) {
    clear();
    final t = now ?? DateTime.now();
    for (final e in (j['turns'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      final m = MemoryTurn.fromJson(e);
      // Stale turns are dropped; anything kept is re-redacted in case the rules changed.
      if (t.difference(m.at) <= maxAge) turns.add(m.copyWith(topic: topicOf(m.topic, '')));
    }
    while (turns.length > maxTurns) {
      turns.removeAt(0);
    }
    if (turns.isNotEmpty) {
      lastQuestion = topicOf(j['last_question'] as String? ?? '', '');
      lastRefs = (j['last_refs'] as List? ?? const []).cast<String>().take(8).toList();
    }
  }

  Future<void> load() async {
    final f = file;
    if (f == null || !await f.exists()) return;
    try {
      fromJson(jsonDecode(await f.readAsString()) as Map<String, dynamic>);
    } catch (_) {
      clear();
    }
  }

  Future<void> save() async {
    final f = file;
    if (f == null) return;
    await f.parent.create(recursive: true);
    if (turns.isEmpty) {
      if (await f.exists()) await f.delete();
      return;
    }
    await f.writeAsString(jsonEncode(toJson()), flush: true);
  }
}

class MemoryTurn {
  final DateTime at;
  final String lab, kind, detail, topic;
  final List<String> refs;
  MemoryTurn({required this.at, required this.lab, required this.kind, required this.detail, required this.topic, required this.refs});

  MemoryTurn copyWith({String? topic}) => MemoryTurn(at: at, lab: lab, kind: kind, detail: detail, topic: topic ?? this.topic, refs: refs);

  Map<String, dynamic> toJson() => {'at': at.millisecondsSinceEpoch, 'lab': lab, 'kind': kind, 'detail': detail, 'topic': topic, 'refs': refs};

  factory MemoryTurn.fromJson(Map<String, dynamic> j) => MemoryTurn(
        at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int? ?? 0),
        lab: j['lab'] as String? ?? 'none',
        kind: j['kind'] as String? ?? '',
        detail: j['detail'] as String? ?? '',
        topic: j['topic'] as String? ?? '',
        refs: (j['refs'] as List? ?? const []).cast<String>().take(4).toList(),
      );
}
