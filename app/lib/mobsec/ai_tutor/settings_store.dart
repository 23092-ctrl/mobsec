import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

enum AiTutorProviderKind { hosted, byok, none }

class AiTutorSettings {
  static const defaultEndpoint = 'https://api.openai.com/v1';
  static const defaultHostedEndpoint = String.fromEnvironment('MOBSEC_AI_GATEWAY_URL', defaultValue: '');
  static const defaultHostedToken = String.fromEnvironment('MOBSEC_AI_GATEWAY_TOKEN', defaultValue: '');
  static const providerId = 'openai-compatible';
  static const hostedProviderId = 'mobsec-gateway';

  final bool enabled;
  final AiTutorMode mode;
  final String endpoint;
  final String model;
  final String hostedEndpoint;
  final bool includePasted;
  final String consentFingerprint;

  const AiTutorSettings({
    this.enabled = false,
    this.mode = AiTutorMode.automatic,
    this.endpoint = defaultEndpoint,
    this.model = '',
    this.hostedEndpoint = defaultHostedEndpoint,
    this.includePasted = false,
    this.consentFingerprint = '',
  });

  static Uri? endpointUri(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    if (uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) return null;
    return uri;
  }

  static Uri? hostedTutorUri(String raw) {
    final base = endpointUri(raw);
    if (base == null) return null;
    final path = base.path.replaceAll(RegExp(r'/+$'), '');
    return base.replace(path: '$path/v1/tutor');
  }

  Uri? byokChatCompletionsUri() {
    final base = endpointUri(endpoint);
    if (base == null) return null;
    final path = base.path.replaceAll(RegExp(r'/+$'), '');
    return base.replace(path: '$path/chat/completions');
  }

  bool get byokConfigured => model.trim().isNotEmpty && endpointUri(endpoint) != null;
  bool get hostedConfigured => endpointUri(hostedEndpoint) != null;

  AiTutorProviderKind get activeProvider {
    if (!enabled || mode == AiTutorMode.offline) return AiTutorProviderKind.none;
    if (mode == AiTutorMode.byok) return byokConfigured ? AiTutorProviderKind.byok : AiTutorProviderKind.none;
    if (mode == AiTutorMode.hosted) return hostedConfigured ? AiTutorProviderKind.hosted : AiTutorProviderKind.none;
    // Automatic: hosted only when configured; never route implicitly to BYOK.
    if (hostedConfigured) return AiTutorProviderKind.hosted;
    return AiTutorProviderKind.none;
  }

  bool get configured => activeProvider != AiTutorProviderKind.none;

  String get providerLabel => switch (activeProvider) {
    AiTutorProviderKind.hosted => hostedProviderId,
    AiTutorProviderKind.byok => providerId,
    AiTutorProviderKind.none => 'none',
  };

  String get endpointForFingerprint => switch (activeProvider) {
    AiTutorProviderKind.hosted => endpointUri(hostedEndpoint)?.toString() ?? '',
    AiTutorProviderKind.byok => endpointUri(endpoint)?.toString() ?? '',
    AiTutorProviderKind.none => '',
  };

  String get modelForFingerprint => switch (activeProvider) {
    AiTutorProviderKind.byok => model.trim(),
    AiTutorProviderKind.hosted => 'hosted',
    AiTutorProviderKind.none => '',
  };

  String get fingerprint => '$providerLabel|${mode.name}|$endpointForFingerprint|$modelForFingerprint';

  bool get consented => consentFingerprint.isNotEmpty && consentFingerprint == fingerprint;

  Uri chatCompletionsUri() => byokChatCompletionsUri()!;

  AiTutorSettings copyWith({
    bool? enabled,
    AiTutorMode? mode,
    String? endpoint,
    String? model,
    String? hostedEndpoint,
    bool? includePasted,
    String? consentFingerprint,
  }) => AiTutorSettings(
    enabled: enabled ?? this.enabled,
    mode: mode ?? this.mode,
    endpoint: endpoint ?? this.endpoint,
    model: model ?? this.model,
    hostedEndpoint: hostedEndpoint ?? this.hostedEndpoint,
    includePasted: includePasted ?? this.includePasted,
    consentFingerprint: consentFingerprint ?? this.consentFingerprint,
  );

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'mode': mode.name,
    'endpoint': endpoint,
    'model': model,
    'hosted_endpoint': hostedEndpoint,
    'include_pasted': includePasted,
    'consent_fingerprint': consentFingerprint,
  };

  factory AiTutorSettings.fromJson(Map<String, dynamic> j) => AiTutorSettings(
    enabled: j['enabled'] as bool? ?? false,
    mode:
        AiTutorMode.values.where((m) => m.name == j['mode']).firstOrNull ??
        ((j['enabled'] as bool? ?? false) ? AiTutorMode.byok : AiTutorMode.automatic),
    endpoint: j['endpoint'] as String? ?? defaultEndpoint,
    model: j['model'] as String? ?? '',
    hostedEndpoint: j['hosted_endpoint'] as String? ?? defaultHostedEndpoint,
    includePasted: j['include_pasted'] as bool? ?? false,
    consentFingerprint: j['consent_fingerprint'] as String? ?? '',
  );
}

class AiTutorSettingsStore extends ChangeNotifier {
  static const _key = 'ai_tutor_settings_v1';

  AiTutorSettingsStore();

  static final instance = AiTutorSettingsStore();

  SharedPreferences? _prefs;

  AiTutorSettings value = const AiTutorSettings();
  bool loaded = false;

  bool get needsConsent => value.enabled && value.configured && !value.consented;

  bool get needsHostedConsent => needsConsent && value.activeProvider == AiTutorProviderKind.hosted;
  bool get needsByokConsent => needsConsent && value.activeProvider == AiTutorProviderKind.byok;

  Future<SharedPreferences> get _preferences async => _prefs ??= await SharedPreferences.getInstance();

  Future<void> load() async {
    final prefs = await _preferences;
    final raw = prefs.getString(_key);
    if (raw == null) {
      value = const AiTutorSettings();
    } else {
      try {
        value = AiTutorSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        value = const AiTutorSettings();
      }
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> update(AiTutorSettings Function(AiTutorSettings) change) async {
    final old = value;
    final next = change(old);
    final configChanged =
        next.endpoint != old.endpoint ||
        next.model.trim() != old.model.trim() ||
        next.enabled != old.enabled ||
        next.mode != old.mode ||
        next.hostedEndpoint != old.hostedEndpoint;
    final stored = configChanged ? next.copyWith(consentFingerprint: '') : next;
    value = stored;
    final prefs = await _preferences;
    await prefs.setString(_key, jsonEncode(stored.toJson()));
    loaded = true;
    notifyListeners();
  }

  Future<void> grantConsent() => update((s) => s.copyWith(consentFingerprint: s.fingerprint));

  Future<void> clear() async {
    value = const AiTutorSettings();
    final prefs = await _preferences;
    await prefs.remove(_key);
    notifyListeners();
  }
}
