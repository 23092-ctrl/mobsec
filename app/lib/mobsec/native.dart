import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Bindings to `libmobsec_core` (Rust, core/mobsec-ffi): the offline coach (MOBSEC-SLM) and
/// knowledge-base search. Every call returns `{"ok":…,"value"|"error":…}`.
class MobsecNative {
  final DynamicLibrary _lib;
  MobsecNative._(this._lib);

  static MobsecNative? _instance;

  /// Opens the library (each isolate gets its own handle on the same process-wide library).
  static MobsecNative open() => _instance ??= MobsecNative._(DynamicLibrary.open(
      Platform.isAndroid || Platform.isLinux ? 'libmobsec_core.so' : 'mobsec_core.dll'));

  late final _free = _lib.lookupFunction<Void Function(Pointer<Utf8>), void Function(Pointer<Utf8>)>('ms_string_free');
  late final _init = _lib.lookupFunction<Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>),
      Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>)>('ms_init');
  late final _begin = _lib.lookupFunction<Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>),
      Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>)>('ms_coach_begin');
  late final _finish = _lib.lookupFunction<Pointer<Utf8> Function(Pointer<Utf8>), Pointer<Utf8> Function(Pointer<Utf8>)>(
      'ms_coach_finish');
  late final _search = _lib.lookupFunction<Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>, Uint32),
      Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>, int)>('ms_search');

  late final _tutor = _lib.lookupFunction<
      Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Uint32, Uint32),
      Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, int, int)>('ms_tutor');

  late final _guard = _lib.lookupFunction<Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>), Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>)>('ms_guard');
  late final _lessons = _lib.lookupFunction<Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>), Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>)>('ms_lessons');
  late final _trainer = _lib.lookupFunction<Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>),
      Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>)>('ms_trainer');

  dynamic _unwrap(Pointer<Utf8> p) {
    final s = p.toDartString();
    _free(p);
    final env = jsonDecode(s) as Map<String, dynamic>;
    if (env['ok'] != true) throw StateError(env['error'] as String? ?? 'native error');
    return env['value'];
  }

  T _with<T>(List<String> args, T Function(List<Pointer<Utf8>>) f) {
    final ptrs = args.map((a) => a.toNativeUtf8()).toList();
    try {
      return f(ptrs);
    } finally {
      for (final p in ptrs) {
        malloc.free(p);
      }
    }
  }

  Map<String, dynamic> init(String modelPath, String kbDir) =>
      _with([modelPath, kbDir], (p) => _unwrap(_init(p[0], p[1])) as Map<String, dynamic>);

  Map<String, dynamic> begin(String lang, String ctx, String user) =>
      _with([lang, ctx, user], (p) => _unwrap(_begin(p[0], p[1], p[2])) as Map<String, dynamic>);

  Map<String, dynamic> finish(String result) => _with([result], (p) => _unwrap(_finish(p[0])) as Map<String, dynamic>);

  /// Challenge help (no model call): `{intent: none|hint|solution|flag, kind?, level?, total?, used?, text?}`.
  Map<String, dynamic> tutor(String lang, String user,
          {required List<String> hints, String solution = '', String objective = '', String firstStep = '', required int used, required bool solved}) =>
      _with([lang, user, hints.join('\u001f'), solution, objective, firstStep],
          (p) => _unwrap(_tutor(p[0], p[1], p[2], p[3], p[4], p[5], used, solved ? 1 : 0)) as Map<String, dynamic>);

  /// Before the model: `{guard: none|progress|refuse, text?}`.
  Map<String, dynamic> guard(String lang, String user) => _with([lang, user], (p) => _unwrap(_guard(p[0], p[1])) as Map<String, dynamic>);

  /// Indexes the lessons' sections (lesson_index.dart) for the trainer; returns how many lessons.
  int lessons(String lang, String tsv) => int.parse('${_with([lang, tsv], (p) => _unwrap(_lessons(p[0], p[1])))}');

  /// One message through the trainer pipeline (core/slm-runtime/src/trainer.rs).
  Map<String, dynamic> trainer(String lang, String ctx, String user) =>
      _with([lang, ctx, user], (p) => _unwrap(_trainer(p[0], p[1], p[2])) as Map<String, dynamic>);

  List<dynamic> search(String lang, String query, int k) =>
      _with([lang, query], (p) => _unwrap(_search(p[0], p[1], k)) as List<dynamic>);
}
