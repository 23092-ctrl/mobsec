import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../l10n.dart';
import 'app_functions.dart';
import 'labs.dart';
import 'lessons.dart';
import 'native.dart';
import 'progress.dart';
import 'toolbox.dart';

/// One message in the coach conversation.
class CoachMessage {
  final bool user;
  final String text;
  /// "model" (the model's answer, which passed every grounding check), "documented" (a
  /// verbatim excerpt of [docId], shown because the answer was rejected), "app" (facts from the
  /// function the app ran), "none" (nothing reliable to show), "system" (what the app did,
  /// e.g. an installation result). See coach_presentation.dart.
  final String source;
  final String? docId;
  /// The language the coach answered in (the question's).
  final String lang;
  final String? call; // "check_tool_compatibility nmap → tool=…"
  String? propose; // "install nmap" until the user answers
  final List<String> docs;
  CoachMessage({required this.user, required this.text, this.source = 'system', this.docId, this.lang = 'en', this.call, this.propose, this.docs = const []});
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
      for (final f in ['mobsec-slm.mbai', 'kb_en.tsv', 'kb_fr.tsv', 'tools.tsv']) {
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
    final lang = questionLanguage(question, appLanguage.value == 'fr' ? 'fr' : 'en');
    messages.add(CoachMessage(user: true, text: question.trim()));
    busy = true;
    notifyListeners();
    try {
      final q = question.trim();
      // In a lab, a help request gets the lab's own hints, one level at a time (never the
      // model, which answered every such request with "I can't give the flag").
      // Rules the model cannot override: refusing attacks on others and malware writing, and
      // answering "what next?" from the learning path.
      final g = await Isolate.run(() => MobsecNative.open().guard(lang, q));
      if (g['guard'] == 'refuse') {
        messages.add(CoachMessage(user: false, text: g['text'] as String, source: 'guard', lang: lang));
        busy = false;
        notifyListeners();
        return;
      }
      if (g['guard'] == 'progress') {
        final step = Progress.instance.nextStep();
        if (step != null && step.kind != 'done') {
          final title = step.labId != null
              ? (LabManager.instance.byId(step.labId!) == null ? step.labId! : shownTitle(LabManager.instance.byId(step.labId!)!, lang))
              : (lessons.where((l) => l.id == step.lessonId).firstOrNull?.title[lang] ?? step.lessonId ?? '');
          final head = lang == 'fr' ? 'Ensuite : $title' : 'Next: $title';
          messages.add(CoachMessage(user: false, text: '$head\n${step.reason[lang] ?? ''}', source: 'path', lang: lang));
          busy = false;
          notifyListeners();
          return;
        }
      }
      if (lab != 'none' && await _tutor(q, lab, lang)) {
        busy = false;
        notifyListeners();
        return;
      }
      final online = await AppFunctions.online();
      final ctx = 'screen=$screen lang=$lang online=${online ? 'yes' : 'no'} lab=$lab';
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
        docId: r['doc_id'] as String?,
        lang: lang,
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

  /// Progressive hints for [labId] (see core/slm-runtime/src/tutor.rs). Hints shown here count
  /// like the lab page's "Show a hint" (they lower the evidence a solve gives); seeing the
  /// method before solving counts as one more. Returns false when [q] is not a help request.
  Future<bool> _tutor(String q, String labId, String lang) async {
    final l = LabManager.instance.byId(labId);
    if (l == null) return false;
    final p = Progress.instance;
    final used = p.hints[labId] ?? 0, solved = p.solvedAt.containsKey(labId);
    // An unsolved case: its brief, never its classified objective, and no method before the
    // solve (the debrief explains it afterwards).
    final hidden = concealed(l);
    final hints = l.hints(lang), solution = hidden ? '' : l.solution(lang), objective = l.isCase ? l.brief(lang) : l.objective(lang);
    final first = l.steps(lang).firstOrNull ?? '';
    final t = await Isolate.run(() => MobsecNative.open().tutor(lang, q,
        hints: hints, solution: solution, objective: objective, firstStep: first, used: used, solved: solved));
    if (t['intent'] == 'none' || t['text'] == null) return false;
    for (var i = used; i < (t['used'] as int); i++) {
      await p.hintUsed(labId);
    }
    if (t['kind'] == 'solution_masked' && !solved) await p.hintUsed(labId);
    messages.add(CoachMessage(user: false, text: t['text'] as String, source: 'tutor', docId: '${t['kind']}:${t['level']}/${t['total']}', lang: lang));
    return true;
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

/// The language the question is written in (the coach answers in it), or [fallback] when unclear.
String questionLanguage(String q, String fallback) {
  const fr = {'je', 'tu', 'comment', 'quoi', 'est', 'les', 'des', 'pour', 'avec', 'une', 'un', 'le', 'la', 'du', 'mon', 'ma', 'mes',
    'pourquoi', 'quel', 'quelle', 'où', 'ça', 'marche', 'faire', 'installer', 'bonjour', 'salut', 'merci', 'dans', 'sur', 'pas', 'qui', 'que'};
  const en = {'the', 'how', 'what', 'is', 'do', 'does', 'can', 'why', 'i', 'my', 'to', 'with', 'a', 'an', 'of', 'in', 'on', 'work',
    'works', 'install', 'hello', 'hi', 'hey', 'thanks', 'please', 'where', 'which', 'who', 'it', 'this', 'not', 'and', 'you'};
  final words = q.toLowerCase().split(RegExp(r"[^a-zàâçéèêëîïôûùüÿœ']+")).expand((w) => w.split("'")).where((w) => w.isNotEmpty);
  var f = RegExp(r'[àâçéèêëîïôûùüÿœ]').hasMatch(q.toLowerCase()) ? 1 : 0, e = 0;
  for (final w in words) {
    if (fr.contains(w)) f++;
    if (en.contains(w)) e++;
  }
  return f > e ? 'fr' : e > f ? 'en' : fallback;
}
