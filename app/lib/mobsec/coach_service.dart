import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../l10n.dart';
import 'app_functions.dart';
import 'native.dart';
import 'toolbox.dart';

/// One message in the coach conversation.
class CoachMessage {
  final bool user;
  final String text;
  /// "model" (the model's checked answer), "documented" (facts shown because the model's
  /// answer failed a check), "system" (what the app did, e.g. an installation result).
  final String source;
  final String? call; // "check_tool_compatibility nmap → tool=…"
  String? propose; // "install nmap" until the user answers
  final List<String> docs;
  CoachMessage({required this.user, required this.text, this.source = 'model', this.call, this.propose, this.docs = const []});
}

/// MOBSEC's offline coach: MOBSEC-SLM (trained from scratch, int8, run by core/mobsec-ffi) with
/// local document search and read-only app functions. No network is used.
class CoachService extends ChangeNotifier {
  CoachService._();
  static final instance = CoachService._();

  final messages = <CoachMessage>[];
  bool ready = false, busy = false;
  String? error;

  /// Copies the model and knowledge base out of the app's assets (once), then loads them.
  Future<void> init() async {
    if (ready) return;
    try {
      final dir = Directory(p.join((await getApplicationSupportDirectory()).path, 'mobsec', 'coach'));
      await dir.create(recursive: true);
      for (final f in ['mobsec-slm.mbai', 'kb_en.tsv', 'kb_fr.tsv']) {
        final data = await rootBundle.load('assets/mobsec/$f');
        final out = File(p.join(dir.path, f));
        if (!await out.exists() || await out.length() != data.lengthInBytes) {
          await out.writeAsBytes(data.buffer.asUint8List(), flush: true);
        }
      }
      final model = p.join(dir.path, 'mobsec-slm.mbai');
      await Isolate.run(() => MobsecNative.open().init(model, dir.path));
      ready = true;
    } catch (e) {
      error = '$e';
    }
    notifyListeners();
  }

  /// One question. `screen` and `lab` describe where the user is, as the model was trained.
  Future<void> ask(String question, {String screen = 'home', String lab = 'none'}) async {
    if (!ready || busy || question.trim().isEmpty) return;
    final lang = appLanguage.value == 'fr' ? 'fr' : 'en';
    messages.add(CoachMessage(user: true, text: question.trim()));
    busy = true;
    notifyListeners();
    try {
      final online = await AppFunctions.online();
      final ctx = 'screen=$screen lang=$lang online=${online ? 'yes' : 'no'} lab=$lab';
      final q = question.trim();
      var r = await Isolate.run(() => MobsecNative.open().begin(lang, ctx, q));
      String? callText;
      if (r['done'] != true) {
        final call = r['call'] as Map<String, dynamic>;
        final name = call['name'] as String, arg = call['arg'] as String;
        final result = await AppFunctions.run(name, arg, lang: lang);
        callText = '$name $arg → $result'.trim();
        r = await Isolate.run(() => MobsecNative.open().finish(result));
      }
      // The app, not the model, offers the install button when the check says the tool is
      // available and missing (the model may forget to propose it).
      var propose = r['propose'] as String?;
      final res = (r['call'] as Map?)?['result'] as String? ?? '';
      final pkg = RegExp(r'package=(\S+)').firstMatch(res)?.group(1);
      if (propose == null && pkg != null && res.contains('available=yes') && res.contains('installed=no')) {
        propose = 'install $pkg';
      }
      messages.add(CoachMessage(
        user: false,
        text: r['text'] as String,
        source: r['source'] as String,
        call: callText,
        propose: propose,
        docs: (r['docs'] as List).cast<String>(),
      ));
    } catch (e) {
      messages.add(CoachMessage(user: false, text: tr('The coach failed: $e', 'Le coach a échoué : $e'), source: 'system'));
    }
    busy = false;
    notifyListeners();
  }

  /// The user confirmed a proposal: install through Alpine's package manager, then report what
  /// the check found (never what the model said).
  Future<void> confirm(CoachMessage m) async {
    final prop = m.propose;
    m.propose = null;
    if (prop == null || !prop.startsWith('install ')) return;
    final t = Toolbox.instance.byName(prop.substring(8));
    if (t == null) {
      messages.add(CoachMessage(user: false, text: tr('Unknown package.', 'Paquet inconnu.'), source: 'system'));
      notifyListeners();
      return;
    }
    busy = true;
    messages.add(CoachMessage(user: false, text: tr('Installing ${t.package}…', 'Installation de ${t.package}…'), source: 'system'));
    notifyListeners();
    final (ok, out) = await Toolbox.instance.install(t);
    messages.add(CoachMessage(
      user: false,
      source: 'system',
      text: ok
          ? tr('${t.id} is installed: the command ${t.id} now exists. Try: ${t.example}',
              '${t.id} est installé : la commande ${t.id} existe maintenant. Essaie : ${t.example}')
          : tr('Installation failed. apk said:\n$out', 'L\'installation a échoué. apk a répondu :\n$out'),
    ));
    busy = false;
    notifyListeners();
  }

  void decline(CoachMessage m) {
    m.propose = null;
    notifyListeners();
  }
}
