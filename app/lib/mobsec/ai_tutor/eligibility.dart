import 'models.dart';
import 'settings_store.dart';

class OnlineTutorPolicy {
  static const _onlineKinds = {'uncertain', 'none'};

  const OnlineTutorPolicy();

  static Map<String, String> parseContext(String ctx) => {
    for (final line in ctx.split('\n'))
      if (line.contains('=')) line.substring(0, line.indexOf('=')): line.substring(line.indexOf('=') + 1),
  };

  static bool activeUnsolvedLab(Map<String, String> ctx) {
    final lab = ctx['lab'] ?? 'none';
    if (lab.isEmpty || lab == 'none') return false;
    return ctx['lab_solved'] != 'yes';
  }

  /// A lab is protected while unsolved, concealed, or an unguided case.
  /// A solved guided lab with a visible category is outside this gate.
  static bool protectedChallenge(Map<String, String> ctx) {
    final lab = ctx['lab'] ?? 'none';
    if (lab.isEmpty || lab == 'none') return false;
    if ((ctx['lab_solved'] ?? 'no') != 'yes') return true;
    if (ctx['lab_concealed'] == 'yes') return true;
    return ctx['lab_mode'] == 'unguided';
  }

  static bool unsafeExplanationQuestion(String question) {
    final q = question.trim();
    if (RegExp(r'MOBSEC\s*\{', caseSensitive: false).hasMatch(q)) return true;
    return RegExp(
      r'\b(flag|drapeau|checkpoint|points? de contrôle|solution|checker|vérificateur|hidden|hidden technique|technique cachée)\b',
      caseSensitive: false,
    ).hasMatch(q);
  }

  OnlineEligibility _configuration(AiTutorSettings settings, Map<String, String> ctx, bool hasKey, bool consented) {
    if (!settings.enabled || settings.mode == AiTutorMode.offline) {
      return const OnlineEligibility(false, OnlineEligibilityReason.disabled);
    }
    if (!settings.configured) return const OnlineEligibility(false, OnlineEligibilityReason.notConfigured);
    if (settings.activeProvider == AiTutorProviderKind.byok && !hasKey) {
      return const OnlineEligibility(false, OnlineEligibilityReason.noKey);
    }
    if (!consented) return const OnlineEligibility(false, OnlineEligibilityReason.consentRequired);
    if (protectedChallenge(ctx)) return const OnlineEligibility(false, OnlineEligibilityReason.activeChallenge);
    return const OnlineEligibility(true, OnlineEligibilityReason.ok);
  }

  OnlineEligibility decide({
    required LocalTutorDecision local,
    required Map<String, String> ctx,
    required AiTutorSettings settings,
    required bool hasKey,
    required bool consented,
    required bool payloadAllowed,
  }) {
    final config = _configuration(settings, ctx, hasKey, consented);
    if (!config.allowed) return config;
    if (local.guard == 'refuse') return const OnlineEligibility(false, OnlineEligibilityReason.unsafeQuestion);
    if (!_onlineKinds.contains(local.kind)) {
      return const OnlineEligibility(false, OnlineEligibilityReason.localAnswerAvailable);
    }
    if (!payloadAllowed) return const OnlineEligibility(false, OnlineEligibilityReason.payloadBlocked);
    return const OnlineEligibility(true, OnlineEligibilityReason.ok);
  }

  /// Main coach: configuration, key, consent and active-challenge gates, plus the local safety guard and the
  /// payload check. Unlike [decide], it does not require the local coach to be unsure first.
  OnlineEligibility decidePrimary({
    required LocalTutorDecision local,
    required Map<String, String> ctx,
    required AiTutorSettings settings,
    required bool hasKey,
    required bool consented,
    required bool payloadAllowed,
  }) {
    final config = _configuration(settings, ctx, hasKey, consented);
    if (!config.allowed) return config;
    if (local.guard == 'refuse') return const OnlineEligibility(false, OnlineEligibilityReason.unsafeQuestion);
    if (unsafeExplanationQuestion(local.question)) {
      return const OnlineEligibility(false, OnlineEligibilityReason.protectedQuestion);
    }
    if (!payloadAllowed) return const OnlineEligibility(false, OnlineEligibilityReason.payloadBlocked);
    return const OnlineEligibility(true, OnlineEligibilityReason.ok);
  }

  /// Narrow path: only an explicit re-explanation of one already retrieved lesson excerpt.
  OnlineEligibility decideExplanation({
    required LocalTutorDecision local,
    required Map<String, String> ctx,
    required AiTutorSettings settings,
    required bool hasKey,
    required bool consented,
    required bool payloadAllowed,
    required bool exactSourceAvailable,
  }) {
    final config = _configuration(settings, ctx, hasKey, consented);
    if (!config.allowed) return config;
    if (local.guard == 'refuse') return const OnlineEligibility(false, OnlineEligibilityReason.unsafeQuestion);
    if (unsafeExplanationQuestion(local.question))
      return const OnlineEligibility(false, OnlineEligibilityReason.protectedQuestion);
    if (local.kind != 'lesson' || local.refs.isEmpty)
      return const OnlineEligibility(false, OnlineEligibilityReason.noLessonSource);
    final id = local.refs.first['id'];
    if (id is! String || !id.startsWith('lesson:'))
      return const OnlineEligibility(false, OnlineEligibilityReason.noLessonSource);
    if (!exactSourceAvailable) return const OnlineEligibility(false, OnlineEligibilityReason.noLessonSource);
    if (!payloadAllowed) return const OnlineEligibility(false, OnlineEligibilityReason.payloadBlocked);
    return const OnlineEligibility(true, OnlineEligibilityReason.ok);
  }
}
