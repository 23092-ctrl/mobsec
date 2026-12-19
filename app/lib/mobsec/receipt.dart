import 'dart:convert';

import 'package:crypto/crypto.dart';

/// An offline-verifiable integrity receipt of the learner's progress.
///
/// What it proves: the payload was not changed after export (any edit without recomputing the
/// hash is detected by `tools/verify_receipt.py`). What it does NOT prove: who made it, or that
/// it was not forged. Anyone can edit the payload and recompute a SHA-256, because there is no
/// secret key. It is an integrity check, not a signature or a certificate.
///
/// File: `{"payload": {...}, "sha256": "<64 hex>"}`, where `sha256` is the SHA-256 of
/// [canonicalJson] of the payload, as UTF-8 bytes.
///
/// Canonical JSON (the same rules as tools/verify_receipt.py):
/// 1. UTF-8 bytes; non-ASCII characters are written as they are, not as \u escapes.
/// 2. Object keys sorted by Unicode code point, at every level.
/// 3. No whitespace: `,` and `:` separators only.
/// 4. Only strings, non-negative integers, objects and arrays (no floats, booleans or null).
/// 5. `version` is 1. Strings match [idPattern] or [devicePattern], so no escaping is needed.
/// 6. `solved` is sorted by `id`; ids are unique.
/// 7. The hash covers the payload only, never the `sha256` field.
class Receipt {
  static const version = 1;
  static final idPattern = RegExp(r'^[a-z0-9][a-z0-9_-]{0,63}$');
  static final devicePattern = RegExp(r'^[0-9a-f]{32}$');

  /// Payload fields, in canonical form.
  final Map<String, Object> payload;
  Receipt._(this.payload);

  /// [skills]: skill → (probability known, 0..1, observations). The probability is stored as an
  /// integer in thousandths (`pk`), because floats are not written identically by Dart and
  /// Python.
  factory Receipt.build({
    required String device,
    required Map<String, int> solvedAt,
    required Map<String, (double, int)> skills,
    required Map<String, int> hints,
    required Map<String, int> wrong,
  }) {
    if (!devicePattern.hasMatch(device)) throw ArgumentError('device id must be 32 hex characters');
    void ids(Iterable<String> keys) {
      for (final k in keys) {
        if (!idPattern.hasMatch(k)) throw ArgumentError('invalid id: $k');
      }
    }
    ids(solvedAt.keys);
    ids(skills.keys);
    ids(hints.keys);
    ids(wrong.keys);
    final solved = solvedAt.entries.map((e) => <String, Object>{'id': e.key, 'ts': e.value}).toList()
      ..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
    return Receipt._({
      'version': version,
      'device': device,
      'solved': solved,
      'skills': {
        for (final e in skills.entries) e.key: <String, Object>{'pk': (e.value.$1.clamp(0.0, 1.0) * 1000).round(), 'n': e.value.$2},
      },
      'hints': {for (final e in hints.entries) e.key: e.value},
      'wrong': {for (final e in wrong.entries) e.key: e.value},
    });
  }

  String get canonical => canonicalJson(payload);
  String get sha256Hex => sha256.convert(utf8.encode(canonical)).toString();

  /// The exported file (canonical too, so it is compact enough for a QR code).
  String get fileJson => canonicalJson({'payload': payload, 'sha256': sha256Hex});

  int get solvedCount => (payload['solved'] as List).length;
}

/// See the rules on [Receipt].
String canonicalJson(Object? v) {
  if (v is String) return jsonEncode(v);
  if (v is int) {
    if (v < 0) throw ArgumentError('negative integer');
    return '$v';
  }
  if (v is List) return '[${v.map(canonicalJson).join(',')}]';
  if (v is Map) {
    final keys = v.keys.cast<String>().toList()..sort(_byCodePoint);
    return '{${keys.map((k) => '${jsonEncode(k)}:${canonicalJson(v[k])}').join(',')}}';
  }
  throw ArgumentError('unsupported value in a receipt: ${v.runtimeType}');
}

/// Python sorts keys by code point; Dart's compareTo compares UTF-16 units. They differ only
/// above U+FFFF, so compare code points explicitly.
int _byCodePoint(String a, String b) {
  final x = a.runes.toList(), y = b.runes.toList();
  for (var i = 0; i < x.length && i < y.length; i++) {
    if (x[i] != y[i]) return x[i] - y[i];
  }
  return x.length - y.length;
}
