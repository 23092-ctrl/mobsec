import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../l10n.dart';
import 'ai_tutor/credential_store.dart';
import 'ai_tutor/eligibility.dart';
import 'ai_tutor/engine.dart';
import 'ai_tutor/models.dart';
import 'ai_tutor/payload_builder.dart';
import 'ai_tutor/settings_store.dart';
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
  final String? question;
  final String? localKind;
  final bool onlineEligible;
  final bool explainEligible;

  /// The local answer an online explanation refers to; never null for an explanation message.
  final int? replyTo;
  CoachMessage({
    required this.user,
    required this.text,
    this.source = 'system',
    this.docId,
    this.lang = 'en',
    this.call,
    this.propose,
    this.docs = const [],
    this.notice,
    this.explanation,
    this.refs = const [],
    this.millis,
    this.question,
    this.localKind,
    this.onlineEligible = false,
    this.explainEligible = false,
    this.replyTo,
  });
}

/// MOBSEC's offline coach: MOBSEC-SLM (trained from scratch, int8, run by core/mobsec-ffi) with
/// local document search and read-only app functions. No network is used.
class CoachService extends ChangeNotifier {
  CoachService._() {
    online = OnlineTutorEngine(settings: settings, credentials: credentials);
  }
  static final instance = CoachService._();

  final LocalTutorEngine local = const FfiLocalTutorEngine();
  final AiTutorSettingsStore settings = AiTutorSettingsStore.instance;
  final AiCredentialStore credentials = const SecureAiCredentialStore();
  late final OnlineTutorEngine online;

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
      await settings.load();
      for (final f in [
        'mobsec-slm.mbai',
        'kb_en.tsv',
        'kb_fr.tsv',
        'tools.tsv',
        'trainer_ref_en.tsv',
        'trainer_ref_fr.tsv',
      ]) {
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
      final ctx = await TrainerContext.current(
        lang: lang,
        lastQuestion: memory.lastQuestion,
        lastRefs: memory.lastRefs,
        memory: memory.toCtx(),
      );
      final sw = Stopwatch()..start();
      final decided = await local.ask(lang: lang, ctx: ctx, question: q);
      final r = decided.answer;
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
      var eligible = false;
      var explainEligible = false;
      try {
        final config = settings.value;
        final hasKey = config.activeProvider == AiTutorProviderKind.byok
            ? ((await credentials.read())?.trim().isNotEmpty ?? false)
            : true;
        eligible = const OnlineTutorPolicy()
            .decide(
              local: decided.decision,
              ctx: OnlineTutorPolicy.parseContext(ctx),
              settings: config,
              hasKey: hasKey,
              consented: true,
              payloadAllowed: _payloadAllowed(q, lang, refs),
            )
            .allowed;
        explainEligible = _explanationAllowed(q, lang, refs, decided.decision, ctx, hasKey);
      } catch (_) {
        eligible = false;
        explainEligible = false;
      }
      // Online AI configured and consented: it is the main coach; the local answer is the fallback.
      if (await _answerOnlineFirst(q, lang, ctx, decided.decision, refs, ms)) {
        busy = false;
        notifyListeners();
        return;
      }
      messages.add(
        CoachMessage(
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
          question: q,
          localKind: kind,
          onlineEligible: eligible,
          explainEligible: explainEligible,
        ),
      );
    } catch (e) {
      messages.add(
        CoachMessage(user: false, text: tr('The coach failed: $e', 'Le coach a échoué : $e'), source: 'system'),
      );
    }
    busy = false;
    notifyListeners();
  }

  /// Whether online AI is the main coach right now (configured, key present for BYOK, consent given).
  Future<bool> get onlineIsMainCoach async {
    final config = settings.value;
    if (!config.enabled || config.activeProvider == AiTutorProviderKind.none || !config.consented) return false;
    if (config.activeProvider == AiTutorProviderKind.byok) {
      return ((await credentials.read())?.trim().isNotEmpty ?? false);
    }
    return true;
  }

  /// Online-first answer. Returns true when an online answer was shown; false to show the local answer
  /// (online not active, blocked by a safety gate, or failed — a short note explains a failure).
  Future<bool> _answerOnlineFirst(
    String q,
    String lang,
    String ctx,
    LocalTutorDecision local,
    List<Map<String, dynamic>> refs,
    int localMillis,
  ) async {
    if (!await onlineIsMainCoach) return false;
    final parsed = OnlineTutorPolicy.parseContext(ctx);
    // Protected challenge or flag-seeking question: the local coach answers alone, nothing is sent.
    if (local.guard == 'refuse' || OnlineTutorPolicy.protectedChallenge(parsed)) return false;
    final config = settings.value;
    final hosted = config.activeProvider == AiTutorProviderKind.hosted;
    final sw = Stopwatch()..start();
    TutorPayload payload;
    try {
      payload = const TutorPayloadBuilder().build(
        question: q,
        lang: lang,
        localRefs: refs,
        includePasted: config.includePasted,
        primary: true,
      );
    } on PayloadBlocked catch (e) {
      messages.add(_note(lang, tr('Nothing was sent online: $e Local answer below.', 'Rien n\'a été envoyé en ligne : $e Réponse locale ci-dessous.')));
      return false;
    }
    final outcome = await online.coach(payload: payload, local: local, ctx: parsed);
    final error = outcome.error;
    if (error != null) {
      messages.add(_note(lang, tr('Online coach unavailable: ${_failureText(error)}. Local answer below.',
          'Coach en ligne indisponible : ${_failureText(error)}. Réponse locale ci-dessous.')));
      return false;
    }
    final answer = outcome.answer!;
    if (answer.uncertain || answer.text.isEmpty) {
      messages.add(_note(lang, tr('The online AI was not sure. Local answer below.', 'L\'IA en ligne n\'était pas sûre. Réponse locale ci-dessous.')));
      return false;
    }
    final general = answer.refs.isEmpty;
    messages.add(
      CoachMessage(
        user: false,
        source: 'online',
        text: answer.text,
        docId: '${hosted ? 'hosted' : 'byok'}:${config.modelForFingerprint}',
        lang: lang,
        // The card label already names the provider and "not verified"; the note only says where it comes from.
        notice: general
            ? tr('General knowledge, not from MOBSEC lessons.', 'Connaissances générales, pas tirées des leçons MOBSEC.')
            : tr('Based on MOBSEC lessons.', 'Basé sur les leçons MOBSEC.'),
        refs: [
          for (final ref in answer.refs) {'id': ref},
        ],
        millis: localMillis + sw.elapsedMilliseconds,
        question: q,
      ),
    );
    return true;
  }

  CoachMessage _note(String lang, String text) => CoachMessage(user: false, source: 'system', lang: lang, text: text);

  bool _payloadAllowed(String q, String lang, List<Map<String, dynamic>> refs) {
    try {
      final payload = const TutorPayloadBuilder().build(
        question: q,
        lang: lang,
        localRefs: refs,
        includePasted: settings.value.includePasted,
      );
      // Same rule as OnlineTutorEngine: only questions backed by MOBSEC lesson excerpts go online,
      // so the button is never offered for a request the engine would block.
      return payload.excerpts.isNotEmpty && payload.excerpts.every((e) => e.id.startsWith('lesson:'));
    } on PayloadBlocked {
      return false;
    }
  }

  bool _explanationAllowed(
    String q,
    String lang,
    List<Map<String, dynamic>> refs,
    LocalTutorDecision decision,
    String ctx,
    bool hasKey,
  ) {
    try {
      final payload = const TutorPayloadBuilder().buildExplanation(
        question: q,
        lang: lang,
        localRefs: refs,
        includePasted: settings.value.includePasted,
      );
      final config = settings.value;
      final keyOk = config.activeProvider == AiTutorProviderKind.byok ? hasKey : true;
      return const OnlineTutorPolicy()
          .decideExplanation(
            local: decision,
            ctx: OnlineTutorPolicy.parseContext(ctx),
            settings: config,
            hasKey: keyOk,
            consented: true,
            payloadAllowed: true,
            exactSourceAvailable:
                payload.excerpts.length == 1 && refs.isNotEmpty && payload.excerpts.single.id == refs.first['id'],
          )
          .allowed;
    } on PayloadBlocked {
      return false;
    }
  }

  Future<void> askOnline(CoachMessage m) async {
    if (m.user || m.question == null || !m.onlineEligible || busy) return;
    final q = m.question!;
    busy = true;
    notifyListeners();
    final sw = Stopwatch()..start();
    try {
      final ctx = await TrainerContext.current(
        lang: m.lang,
        lastQuestion: memory.lastQuestion,
        lastRefs: memory.lastRefs,
        memory: memory.toCtx(),
      );
      final guard = await local.guard(lang: m.lang, question: q);
      final config = settings.value;
      final hasKey = config.activeProvider == AiTutorProviderKind.byok
          ? ((await credentials.read())?.trim().isNotEmpty ?? false)
          : true;
      final payload = const TutorPayloadBuilder().build(
        question: q,
        lang: m.lang,
        localRefs: m.refs,
        includePasted: settings.value.includePasted,
      );
      final localDecision = LocalTutorDecision(
        question: q,
        lang: m.lang,
        kind: m.localKind ?? 'uncertain',
        detail: '',
        guard: guard,
        refs: m.refs,
      );
      final eligibility = const OnlineTutorPolicy().decide(
        local: localDecision,
        ctx: OnlineTutorPolicy.parseContext(ctx),
        settings: config,
        hasKey: hasKey,
        consented: settings.value.consented,
        payloadAllowed: true,
      );
      if (!eligibility.allowed) {
        messages.add(
          CoachMessage(
            user: false,
            source: 'system',
            lang: m.lang,
            text: tr(
              'Online tutor not used: ${_reasonText(eligibility.reason)}. The local answer above still stands.',
              'Tuteur en ligne non utilisé : ${_reasonText(eligibility.reason)}. La réponse locale ci-dessus reste valable.',
            ),
          ),
        );
        return;
      }
      final outcome = await online.ask(
        payload: payload,
        local: localDecision,
        ctx: OnlineTutorPolicy.parseContext(ctx),
      );
      final error = outcome.error;
      if (error != null) {
        messages.add(
          CoachMessage(
            user: false,
            source: 'system',
            lang: m.lang,
            text: tr(
              'Online tutor unavailable: ${_failureText(error)}. The local answer above still stands.',
              'Tuteur en ligne indisponible : ${_failureText(error)}. La réponse locale ci-dessus reste valable.',
            ),
          ),
        );
        return;
      }
      if (outcome.answer!.uncertain) {
        messages.add(_onlineUncertain(m.lang));
        return;
      }
      final providerLabel = config.activeProvider == AiTutorProviderKind.hosted ? 'hosted' : 'byok';
      messages.add(
        CoachMessage(
          user: false,
          source: 'online',
          text: outcome.answer!.text,
          docId: '$providerLabel:${config.modelForFingerprint}',
          lang: m.lang,
          notice: config.activeProvider == AiTutorProviderKind.hosted
              ? tr('Hosted AI answer, not verified by MOBSEC.', 'Réponse IA hébergée, non vérifiée par MOBSEC.')
              : tr(
                  'Online model (your key), not verified by MOBSEC.',
                  'Modèle en ligne (ta clé), non vérifié par MOBSEC.',
                ),
          refs: [
            for (final ref in outcome.answer!.refs) {'id': ref},
          ],
          millis: sw.elapsedMilliseconds,
        ),
      );
    } on PayloadBlocked catch (e) {
      messages.add(
        CoachMessage(
          user: false,
          source: 'system',
          lang: m.lang,
          text: tr('Nothing was sent online: $e', 'Rien n\'a été envoyé en ligne : $e'),
        ),
      );
    } catch (e) {
      messages.add(
        CoachMessage(
          user: false,
          source: 'system',
          lang: m.lang,
          text: tr('The online tutor failed: $e', 'Le tuteur en ligne a échoué : $e'),
        ),
      );
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Explicit second operation: never reached from the standard online button. It re-explains
  /// the exact local lesson excerpt already shown, preserving the local answer and its source.
  Future<void> askOnlineExplanation(CoachMessage m) async {
    if (m.user || m.question == null || !m.explainEligible || m.refs.isEmpty || busy) return;
    final q = m.question!;
    busy = true;
    notifyListeners();
    final sw = Stopwatch()..start();
    try {
      final ctx = await TrainerContext.current(
        lang: m.lang,
        lastQuestion: memory.lastQuestion,
        lastRefs: memory.lastRefs,
        memory: memory.toCtx(),
      );
      final parsed = OnlineTutorPolicy.parseContext(ctx);
      final guard = await local.guard(lang: m.lang, question: q);
      final config = settings.value;
      final hasKey = config.activeProvider == AiTutorProviderKind.byok
          ? ((await credentials.read())?.trim().isNotEmpty ?? false)
          : true;
      final payload = const TutorPayloadBuilder().buildExplanation(
        question: q,
        lang: m.lang,
        localRefs: m.refs,
        includePasted: settings.value.includePasted,
      );
      final refId = payload.excerpts.single.id;
      final localDecision = LocalTutorDecision(
        question: q,
        lang: m.lang,
        kind: 'lesson',
        detail: 'lesson',
        guard: guard,
        refs: m.refs,
      );
      final eligibility = const OnlineTutorPolicy().decideExplanation(
        local: localDecision,
        ctx: parsed,
        settings: config,
        hasKey: hasKey,
        consented: settings.value.consented,
        payloadAllowed: true,
        exactSourceAvailable: payload.excerpts.single.id == m.refs.first['id'],
      );
      if (!eligibility.allowed) {
        messages.add(
          CoachMessage(
            user: false,
            source: 'system',
            lang: m.lang,
            text: tr(
              'Online explanation not used: ${_reasonText(eligibility.reason)}. The local answer above still stands.',
              'Explication en ligne non utilisée : ${_reasonText(eligibility.reason)}. La réponse locale ci-dessus reste valable.',
            ),
          ),
        );
        return;
      }
      final outcome = await online.explain(payload: payload, local: localDecision, ctx: parsed);
      final error = outcome.error;
      if (error != null) {
        messages.add(
          CoachMessage(
            user: false,
            source: 'system',
            lang: m.lang,
            text: tr(
              'Online explanation unavailable: ${_failureText(error)}. The local answer above still stands.',
              'Explication en ligne indisponible : ${_failureText(error)}. La réponse locale ci-dessus reste valable.',
            ),
          ),
        );
        return;
      }
      if (outcome.answer!.uncertain) {
        messages.add(_onlineUncertain(m.lang));
        return;
      }
      final providerLabel = config.activeProvider == AiTutorProviderKind.hosted ? 'hosted' : 'byok';
      messages.add(
        CoachMessage(
          user: false,
          source: 'online',
          text: outcome.answer!.text,
          docId: '$providerLabel-explain:${config.modelForFingerprint}',
          lang: m.lang,
          notice: tr(
            'AI-generated explanation of the local lesson; not verified by MOBSEC.',
            'Explication de la leçon locale générée par l\'IA ; non vérifiée par MOBSEC.',
          ),
          refs: [
            {'id': refId},
          ],
          millis: sw.elapsedMilliseconds,
          question: q,
          localKind: 'lesson',
          replyTo: messages.indexOf(m),
        ),
      );
    } on PayloadBlocked catch (e) {
      messages.add(
        CoachMessage(
          user: false,
          source: 'system',
          lang: m.lang,
          text: tr('Nothing was sent online: $e', 'Rien n\'a été envoyé en ligne : $e'),
        ),
      );
    } catch (e) {
      messages.add(
        CoachMessage(
          user: false,
          source: 'system',
          lang: m.lang,
          text: tr('The online explanation failed: $e', 'L\'explication en ligne a échoué : $e'),
        ),
      );
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  String _reasonText(OnlineEligibilityReason reason) => switch (reason) {
    OnlineEligibilityReason.disabled => tr('Online AI is off', 'L\'IA en ligne est désactivée'),
    OnlineEligibilityReason.notConfigured => tr(
      'no endpoint and model are configured',
      'aucun point d\'accès et modèle ne sont configurés',
    ),
    OnlineEligibilityReason.noKey => tr('no API key is saved', 'aucune clé API n\'est enregistrée'),
    OnlineEligibilityReason.consentRequired => tr(
      'external requests are not consented',
      'les requêtes externes ne sont pas autorisées',
    ),
    OnlineEligibilityReason.unsafeQuestion => tr(
      'the local safety check refused the question',
      'le contrôle local a refusé la question',
    ),
    OnlineEligibilityReason.protectedQuestion => tr(
      'the question asks for protected challenge content',
      'la question demande du contenu protégé du défi',
    ),
    OnlineEligibilityReason.activeChallenge => tr('a lab or challenge is active', 'un lab ou défi est en cours'),
    OnlineEligibilityReason.localAnswerAvailable => tr(
      'the local coach already answered',
      'le coach local a déjà répondu',
    ),
    OnlineEligibilityReason.noLessonSource => tr(
      'no MOBSEC lesson matches this question, so nothing was sent online',
      'aucune leçon MOBSEC ne correspond à cette question, rien n\'a été envoyé en ligne',
    ),
    OnlineEligibilityReason.payloadBlocked => tr(
      'the question contains content that is never sent',
      'la question contient du contenu qui n\'est jamais envoyé',
    ),
    OnlineEligibilityReason.ok => tr('ready', 'prêt'),
  };

  /// The online model said it cannot answer from the supplied MOBSEC lessons: say so plainly.
  CoachMessage _onlineUncertain(String lang) => CoachMessage(
    user: false,
    source: 'system',
    lang: lang,
    text: tr(
      'The online AI could not answer this from MOBSEC\'s lessons either. The local answer above still stands.',
      'L\'IA en ligne n\'a pas pu répondre à partir des leçons de MOBSEC non plus. La réponse locale ci-dessus reste valable.',
    ),
  );

  String _failureText(AiTutorException e) {
    final blocked = RegExp(r'^Online tutor blocked: (\w+)$').firstMatch(e.message);
    if (blocked != null) {
      final reason = OnlineEligibilityReason.values.where((r) => r.name == blocked.group(1)).firstOrNull;
      if (reason != null) return _reasonText(reason);
    }
    final detail = e.providerDetail;
    final base = _failureKindText(e);
    return detail == null ? base : '$base (${tr('provider said', 'le fournisseur a dit')}: "$detail")';
  }

  String _failureKindText(AiTutorException e) => switch (e.kind) {
    AiProviderFailureKind.auth => tr('the provider rejected the API key', 'le fournisseur a refusé la clé API'),
    AiProviderFailureKind.rateLimit => tr('the rate limit was reached', 'la limite de débit a été atteinte'),
    AiProviderFailureKind.credit => tr(
      'the provider account has no credit',
      'le compte du fournisseur n\'a plus de crédit',
    ),
    AiProviderFailureKind.model => tr('the model was rejected', 'le modèle a été refusé'),
    AiProviderFailureKind.contextLength => tr('the request was too long', 'la requête était trop longue'),
    AiProviderFailureKind.timeout => tr('the provider timed out', 'le fournisseur a mis trop de temps'),
    AiProviderFailureKind.network => tr('the provider could not be reached', 'le fournisseur est inaccessible'),
    AiProviderFailureKind.server => tr('the provider had a server error', 'le fournisseur a eu une erreur serveur'),
    AiProviderFailureKind.response => tr('the answer failed validation', 'la réponse n\'a pas passé la validation'),
    AiProviderFailureKind.cancelled => tr('the request was cancelled', 'la requête a été annulée'),
    AiProviderFailureKind.config => tr('the setup is incomplete', 'la configuration est incomplète'),
    AiProviderFailureKind.unknown => tr('an unknown error occurred', 'une erreur inconnue s\'est produite'),
  };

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
    messages.add(
      CoachMessage(
        user: false,
        text: tr('Installing ${t.package}…', 'Installation de ${t.package}…'),
        source: 'system',
      ),
    );
    notifyListeners();
    final (ok, out) = await Toolbox.instance.install(t);
    messages.add(
      CoachMessage(
        user: false,
        source: 'system',
        text: ok
            ? tr(
                '${t.id} is installed: the command ${t.id} now exists. Try: ${t.example}',
                '${t.id} est installé : la commande ${t.id} existe maintenant. Essaie : ${t.example}',
              )
            : tr('Installation failed. apk said:\n$out', 'L\'installation a échoué. apk a répondu :\n$out'),
      ),
    );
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
    'je',
    'tu',
    'il',
    'elle',
    'nous',
    'vous',
    'ils',
    'comment',
    'quoi',
    'est',
    'sont',
    'les',
    'des',
    'pour',
    'avec',
    'une',
    'un',
    'le',
    'la',
    'du',
    'mon',
    'ma',
    'mes',
    'ton',
    'ta',
    'tes',
    'son',
    'sa',
    'ses',
    'pourquoi',
    'quel',
    'quelle',
    'quels',
    'quelles',
    'où',
    'ça',
    'cela',
    'ceci',
    'marche',
    'faire',
    'fait',
    'installer',
    'bonjour',
    'salut',
    'merci',
    'dans',
    'sur',
    'pas',
    'qui',
    'que',
    'mais',
    'donc',
    'car',
    'parce',
    'puisque',
    'avant',
    'après',
    'aussi',
    'très',
    'plus',
    'moins',
    'encore',
    'toujours',
    'jamais',
    'rien',
    'tout',
    'tous',
    'peux',
    'peut',
    'dois',
    'doit',
    'veux',
    'suis',
    'ai',
    'as',
    'avons',
    'sais',
    'explique',
    'montre',
    'donne',
    'dis',
    'aide',
    'leçon',
    'indice',
    'drapeau',
    'oui',
    'non',
    'entre',
    'chez',
    'sans',
    'au',
    'aux',
    'ce',
    'cette',
    'ces',
    'mot',
    'fichier',
    'commande',
    'réseau',
    'sécurité',
    'erreur',
    'valide',
    'bien',
    'j\'ai',
    'c\'est',
  };
  const en = {
    'the',
    'how',
    'what',
    'is',
    'are',
    'was',
    'do',
    'does',
    'did',
    'can',
    'could',
    'should',
    'would',
    'why',
    'i',
    'my',
    'me',
    'to',
    'with',
    'a',
    'an',
    'of',
    'in',
    'on',
    'work',
    'works',
    'install',
    'hello',
    'hi',
    'hey',
    'thanks',
    'please',
    'where',
    'which',
    'who',
    'it',
    'this',
    'that',
    'not',
    'and',
    'you',
    'your',
    'from',
    'by',
    'for',
    'about',
    'because',
    'so',
    'but',
    'if',
    'then',
    'than',
    'there',
    'here',
    'have',
    'has',
    'had',
    'be',
    'been',
    'am',
    'will',
    'just',
    'still',
    'again',
    'explain',
    'show',
    'give',
    'tell',
    'help',
    'hint',
    'flag',
    'lesson',
    'file',
    'command',
    'network',
    'security',
    'error',
    'yes',
    'no',
    'right',
    'think',
    'believe',
    'understand',
    'next',
    'learn',
    'study',
    'mark',
    'solved',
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
