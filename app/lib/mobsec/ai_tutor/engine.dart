import 'dart:isolate';

import '../native.dart';
import 'credential_store.dart';
import 'eligibility.dart';
import 'http_client.dart';
import 'models.dart';
import 'provider.dart';
import 'response_validator.dart';
import 'settings_store.dart';

class LocalTutorResult {
  final LocalTutorDecision decision;
  final Map<String, dynamic> answer;

  const LocalTutorResult(this.decision, this.answer);
}

abstract class LocalTutorEngine {
  Future<LocalTutorResult> ask({required String lang, required String ctx, required String question});

  Future<String> guard({required String lang, required String question});
}

class FfiLocalTutorEngine implements LocalTutorEngine {
  const FfiLocalTutorEngine();

  @override
  Future<LocalTutorResult> ask({required String lang, required String ctx, required String question}) async {
    final result = await Isolate.run(() {
      final n = MobsecNative.open();
      return <String, dynamic>{'guard': n.guard(lang, question), 'answer': n.trainer(lang, ctx, question)};
    });
    final guard = result['guard'] as Map<String, dynamic>;
    final answer = result['answer'] as Map<String, dynamic>;
    final refs = ((answer['refs'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final decision = LocalTutorDecision(
      question: question,
      lang: lang,
      kind: answer['kind'] as String? ?? 'none',
      detail: answer['detail'] as String? ?? '',
      guard: guard['guard'] as String? ?? 'none',
      refs: refs,
    );
    return LocalTutorResult(decision, answer);
  }

  @override
  Future<String> guard({required String lang, required String question}) async {
    final result = await Isolate.run(() => MobsecNative.open().guard(lang, question));
    return result['guard'] as String? ?? 'none';
  }
}

class OnlineTutorEngine {
  final AiTutorSettingsStore settings;
  final AiCredentialStore credentials;
  final AiProviderAdapter provider;
  final AiHttpClient client;
  final TutorResponseValidator validator;
  final OnlineTutorPolicy policy;
  final Duration timeout;

  OnlineTutorEngine({
    AiTutorSettingsStore? settings,
    AiCredentialStore? credentials,
    AiProviderAdapter? provider,
    AiHttpClient? client,
    TutorResponseValidator? validator,
    OnlineTutorPolicy? policy,
    this.timeout = const Duration(seconds: 30),
  }) : settings = settings ?? AiTutorSettingsStore.instance,
       credentials = credentials ?? const SecureAiCredentialStore(),
       provider = provider ?? const AiProviderRouter(),
       client = client ?? DartIoAiHttpClient(),
       validator = validator ?? const TutorResponseValidator(),
       policy = policy ?? const OnlineTutorPolicy();

  Future<OnlineTutorOutcome> ask({
    required TutorPayload payload,
    required LocalTutorDecision local,
    required Map<String, String> ctx,
  }) => _run(payload: payload, local: local, ctx: ctx, explanation: false);

  /// Online AI as the main coach (a 'coach' payload): same consent, key, challenge, guard and payload gates as
  /// [ask], but it does not wait for the local coach to be unsure, and it may answer without a lesson excerpt.
  Future<OnlineTutorOutcome> coach({
    required TutorPayload payload,
    required LocalTutorDecision local,
    required Map<String, String> ctx,
  }) => _run(payload: payload, local: local, ctx: ctx, explanation: false, primary: true);

  /// Narrow second operation: re-explain exactly one already retrieved lesson excerpt.
  /// It cannot be reached from the standard "local answer unavailable" gate.
  Future<OnlineTutorOutcome> explain({
    required TutorPayload payload,
    required LocalTutorDecision local,
    required Map<String, String> ctx,
  }) => _run(payload: payload, local: local, ctx: ctx, explanation: true);

  Future<OnlineTutorOutcome> _run({
    required TutorPayload payload,
    required LocalTutorDecision local,
    required Map<String, String> ctx,
    required bool explanation,
    bool primary = false,
  }) async {
    final config = settings.value;
    final providerKind = config.activeProvider;
    if (!config.enabled || providerKind == AiTutorProviderKind.none) {
      return OnlineTutorOutcome.error(
        AiTutorException(
          AiProviderFailureKind.config,
          config.mode == AiTutorMode.hosted ? 'Hosted AI tutor is not configured.' : 'AI tutor is not ready.',
        ),
      );
    }
    String key = '';
    if (providerKind == AiTutorProviderKind.byok) {
      key = (await credentials.read())?.trim() ?? '';
    }
    final hasKey = providerKind == AiTutorProviderKind.hosted ? true : key.isNotEmpty;
    final exactSource =
        explanation &&
        local.refs.isNotEmpty &&
        payload.excerpts.length == 1 &&
        payload.excerpts.single.id == local.refs.first['id'];
    final eligibility = explanation
        ? policy.decideExplanation(
            local: local,
            ctx: ctx,
            settings: config,
            hasKey: hasKey,
            consented: config.consented,
            payloadAllowed: _payloadAllowed(payload, local, explanation),
            exactSourceAvailable: exactSource,
          )
        : primary
        ? policy.decidePrimary(
            local: local,
            ctx: ctx,
            settings: config,
            hasKey: hasKey,
            consented: config.consented,
            payloadAllowed: _primaryPayloadAllowed(payload),
          )
        : policy.decide(
            local: local,
            ctx: ctx,
            settings: config,
            hasKey: hasKey,
            consented: config.consented,
            payloadAllowed: _payloadAllowed(payload, local, explanation),
          );
    if (!explanation && !primary && payload.excerpts.isEmpty) {
      return OnlineTutorOutcome.error(
        const AiTutorException(AiProviderFailureKind.config, 'Online tutor blocked: noLessonSource'),
      );
    }
    if (!eligibility.allowed) {
      return OnlineTutorOutcome.error(
        AiTutorException(AiProviderFailureKind.config, 'Online tutor blocked: ${eligibility.reason.name}'),
      );
    }
    try {
      final completion = await provider.complete(
        settings: config,
        apiKey: key,
        payload: payload,
        client: client,
        timeout: timeout,
      );
      final answer = validator.parse(
        completion.text,
        allowedRefs: payload.allowedRefs.toSet(),
        question: payload.question,
        excerpts: [for (final e in payload.excerpts) e.text],
        allowGeneral: primary,
      );
      return OnlineTutorOutcome.answer(answer);
    } on AiTutorException catch (e) {
      return OnlineTutorOutcome.error(e);
    } on TutorResponseException catch (e) {
      return OnlineTutorOutcome.error(AiTutorException(AiProviderFailureKind.response, e.message));
    }
  }

  /// Main-coach payload: bounded size, lesson excerpts only (possibly none), no raw context, no flag.
  bool _primaryPayloadAllowed(TutorPayload payload) {
    // charCount counts each excerpt twice (in `user` and in `excerpts`): coach instructions (~900) + headers (~200)
    // + question (<= 800) + 4 excerpts x (520 text + <= 150 id/title) + 4 x 520 again ≈ 6,600. The gateway re-checks
    // each field (question, excerpt count and length) and caps the body at 16 KB.
    if (payload.task != 'coach' || payload.charCount > 7000) return false;
    if (!payload.excerpts.every((e) => e.id.startsWith('lesson:'))) return false;
    final concreteFlag = RegExp(r'MOBSEC\s*\{\s*[A-Za-z0-9_.-]{4,}\s*\}', caseSensitive: false);
    return !payload.user.contains('lab=') && !payload.user.contains('ctx=') && !concreteFlag.hasMatch(payload.user);
  }

  bool _payloadAllowed(TutorPayload payload, LocalTutorDecision local, bool explanation) {
    if (payload.charCount > 2600) return false;
    final allLessons = payload.excerpts.isNotEmpty && payload.excerpts.every((e) => e.id.startsWith('lesson:'));
    if (!allLessons) return false;
    final concreteFlag = RegExp(r'MOBSEC\s*\{\s*[A-Za-z0-9_.-]{4,}\s*\}', caseSensitive: false);
    final noRawContext =
        !payload.user.contains('lab=') && !payload.user.contains('ctx=') && !concreteFlag.hasMatch(payload.user);
    if (!noRawContext) return false;
    if (!explanation) return true;
    return local.refs.isNotEmpty &&
        payload.excerpts.length == 1 &&
        payload.excerpts.single.id == local.refs.first['id'];
  }
}
