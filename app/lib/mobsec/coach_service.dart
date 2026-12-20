import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../l10n.dart';
import 'labs.dart';
import 'lesson_index.dart';
import 'native.dart';
import 'progress.dart';
import 'toolbox.dart';
import 'trainer_context.dart';
import 'trainer_memory.dart';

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
  /// Trainer answers (Batch 9): what was not read in a long message, a model rewording checked
  /// against the excerpt (shown apart from it), the sources quoted, and the time taken.
  final String? notice, explanation;
  final List<Map<String, dynamic>> refs;
  final int? millis;
  CoachMessage({required this.user, required this.text, this.source = 'system', this.docId, this.lang = 'en', this.call, this.propose, this.docs = const [],
      this.notice, this.explanation, this.refs = const [], this.millis});
}

/// MOBSEC's offline coach: MOBSEC-SLM (trained from scratch, int8, run by core/mobsec-ffi) with
/// local document search and read-only app functions. No network is used.
class CoachService extends ChangeNotifier {
  CoachService._();
  static final instance = CoachService._();

  final messages = <CoachMessage>[];
  bool ready = false, busy = false;
  String? error;
  int? initMillis;
  /// Time of the last memory update (record and save), for the evaluation.
  int? memoryMillis;
  /// What the trainer remembers of the conversation (bounded, redacted, on this device only).
  TrainerMemory memory = TrainerMemory();

  /// Copies the model and knowledge base out of the app's assets (once), then loads them.
  Future<void> init() async {
    if (ready) return;
    try {
      final dir = Directory(p.join((await getApplicationSupportDirectory()).path, 'mobsec', 'coach'));
      await dir.create(recursive: true);
      memory = TrainerMemory(file: File(p.join(dir.parent.path, 'trainer_memory.json')));
      await memory.load();
      for (final f in ['mobsec-slm.mbai', 'kb_en.tsv', 'kb_fr.tsv', 'tools.tsv', 'trainer_ref_en.tsv', 'trainer_ref_fr.tsv']) {
        final data = await rootBundle.load('assets/mobsec/$f');
        final out = File(p.join(dir.path, f));
        if (!await out.exists() || await out.length() != data.lengthInBytes) {
          await out.writeAsBytes(data.buffer.asUint8List(), flush: true);
        }
      }
      final model = p.join(dir.path, 'mobsec-slm.mbai');
      final sw = Stopwatch()..start();
      await Isolate.run(() => MobsecNative.open().init(model, dir.path));
      // The lessons, as searchable sections (built from the app's own lesson list).
      final en = lessonSectionsTsv('en'), fr = lessonSectionsTsv('fr');
      await Isolate.run(() {
        final n = MobsecNative.open();
        n.lessons('en', en);
        n.lessons('fr', fr);
      });
      initMillis = sw.elapsedMilliseconds;
      ready = true;
    } catch (e) {
      error = '$e';
    }
    notifyListeners();
  }

  /// One question through the trainer pipeline (core/slm-runtime/src/trainer.rs): the app gives
  /// the facts it recorded; the core decides what to show and whether a hint was asked for.
  Future<void> ask(String question, {String screen = 'home', String lab = 'none'}) async {
    if (!ready || busy || question.trim().isEmpty) return;
    final lang = questionLanguage(question, appLanguage.value == 'fr' ? 'fr' : 'en');
    messages.add(CoachMessage(user: true, text: question.trim()));
    busy = true;
    notifyListeners();
    try {
      final q = question.trim();
      final labNow = LabManager.instance.running ?? LabManager.instance.viewing;
      final labObj = labNow == null ? null : LabManager.instance.byId(labNow);
      final ctx = await TrainerContext.current(lang: lang, lastQuestion: memory.lastQuestion, lastRefs: memory.lastRefs, memory: memory.toCtx());
      final sw = Stopwatch()..start();
      final r = await Isolate.run(() => MobsecNative.open().trainer(lang, ctx, q));
      final ms = sw.elapsedMilliseconds;
      // Only an explicit hint request spends a hint (it lowers the evidence of an independent solve).
      if (r['hint_used'] == true) {
        final id = LabManager.instance.running ?? LabManager.instance.viewing;
        if (id != null) await Progress.instance.hintUsed(id);
      }
      final kind = r['kind'] as String;
      final refs = (r['refs'] as List).cast<Map<String, dynamic>>();
      final sw2 = Stopwatch()..start();
      memory.record(question: q, answer: r, lab: labObj == null ? 'none' : shownId(labObj));
      await memory.save();
      memoryMillis = sw2.elapsedMilliseconds;
      messages.add(CoachMessage(
        user: false,
        text: r['text'] as String,
        source: kind,
        docId: '${r['detail']}:${r['hint_level']}/${r['hint_total']}',
        lang: lang,
        propose: r['propose'] as String?,
        notice: r['notice'] as String?,
        explanation: r['explanation'] as String?,
        refs: refs,
        millis: ms,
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

/// The language the question is written in (the coach answers in it), or [fallback] when unclear.
/// Several independent signals, not a single keyword list: French and English function words,
/// accented letters, French elisions (l', d', qu', c'est, j'ai) and English contractions (don't,
/// it's, I'm). Command names, paths and log text carry no signal and are ignored.
String questionLanguage(String q, String fallback) {
  const fr = {
    'je', 'tu', 'il', 'elle', 'nous', 'vous', 'ils', 'comment', 'quoi', 'est', 'sont', 'les', 'des', 'pour', 'avec', 'une', 'un', 'le', 'la', 'du',
    'mon', 'ma', 'mes', 'ton', 'ta', 'tes', 'son', 'sa', 'ses', 'pourquoi', 'quel', 'quelle', 'quels', 'quelles', 'où', 'ça', 'cela', 'ceci', 'marche',
    'faire', 'fait', 'installer', 'bonjour', 'salut', 'merci', 'dans', 'sur', 'pas', 'qui', 'que', 'mais', 'donc', 'car', 'parce', 'puisque', 'avant',
    'après', 'aussi', 'très', 'plus', 'moins', 'encore', 'toujours', 'jamais', 'rien', 'tout', 'tous', 'peux', 'peut', 'dois', 'doit', 'veux', 'suis',
    'ai', 'as', 'avons', 'sais', 'explique', 'montre', 'donne', 'dis', 'aide', 'leçon', 'indice', 'drapeau', 'oui', 'non', 'entre', 'chez', 'sans',
    'au', 'aux', 'ce', 'cette', 'ces', 'mot', 'fichier', 'commande', 'réseau', 'sécurité', 'erreur', 'valide', 'bien', 'j\'ai', 'c\'est',
  };
  const en = {
    'the', 'how', 'what', 'is', 'are', 'was', 'do', 'does', 'did', 'can', 'could', 'should', 'would', 'why', 'i', 'my', 'me', 'to', 'with', 'a', 'an',
    'of', 'in', 'on', 'work', 'works', 'install', 'hello', 'hi', 'hey', 'thanks', 'please', 'where', 'which', 'who', 'it', 'this', 'that', 'not',
    'and', 'you', 'your', 'from', 'by', 'for', 'about', 'because', 'so', 'but', 'if', 'then', 'than', 'there', 'here', 'have', 'has', 'had', 'be',
    'been', 'am', 'will', 'just', 'still', 'again', 'explain', 'show', 'give', 'tell', 'help', 'hint', 'flag', 'lesson', 'file', 'command',
    'network', 'security', 'error', 'yes', 'no', 'right', 'think', 'believe', 'understand', 'next', 'learn', 'study', 'mark', 'solved',
  };
  final low = q.toLowerCase();
  final words = low.split(RegExp(r"[^a-zàâçéèêëîïôûùüÿœ']+")).where((w) => w.isNotEmpty && w.length < 20).toList();
  var f = 0.0, e = 0.0;
  for (final w in words) {
    if (fr.contains(w)) f += 1;
    if (en.contains(w)) e += 1;
    // French elisions: l'outil, d'un, qu'est, c'est, j'ai, n'est, s'il, m'aider.
    if (RegExp(r"^(l|d|j|qu|c|n|s|m|t)'[a-zàâçéèêëîïôûùüÿœ]").hasMatch(w)) f += 1.5;
    // English contractions: don't, it's, I'm, you're, we've, I'll, can't.
    if (RegExp(r"^[a-z]+'(t|s|m|re|ve|ll|d)$").hasMatch(w) && !RegExp(r"^(l|d|j|qu|c|n|s|m|t)'").hasMatch(w)) e += 1.5;
  }
  f += RegExp(r'[àâçéèêëîïôûùüÿœ]').allMatches(low).length.clamp(0, 3) * 1.0;
  if (f > e) return 'fr';
  if (e > f) return 'en';
  return fallback;
}
