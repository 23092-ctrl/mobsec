import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobcode/mobsec/ai_tutor/credential_store.dart';
import 'package:mobcode/mobsec/ai_tutor/engine.dart';
import 'package:mobcode/mobsec/ai_tutor/http_client.dart';
import 'package:mobcode/mobsec/ai_tutor/models.dart';
import 'package:mobcode/mobsec/ai_tutor/payload_builder.dart';
import 'package:mobcode/mobsec/ai_tutor/provider.dart';
import 'package:mobcode/mobsec/ai_tutor/response_validator.dart';
import 'package:mobcode/mobsec/ai_tutor/settings_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

const canaries = <String>[
  'MOBSEC_FLAG_CANARY_7F21',
  'MOBSEC_SECRET_CANARY_9B42',
  'MOBSEC_ANSWER_CANARY_3D18',
  'MOBSEC_PRIVATE_KEY_CANARY_5A66',
  'MOBSEC_WORKSPACE_CANARY_2C81',
];

class _MemCredentials implements AiCredentialStore {
  _MemCredentials(this.secret);
  String? secret;
  @override
  Future<String?> read() async => secret;
  @override
  Future<void> write(String secret) async => this.secret = secret.trim();
  @override
  Future<void> delete() async => secret = null;
}

class _InstrumentedClient implements AiHttpClient {
  _InstrumentedClient(this.inner, {this.block = false});
  final AiHttpClient inner;
  final bool block;
  int calls = 0;
  final List<Uri> uris = [];
  final List<String> bodies = [];
  final List<Map<String, String>> headers = [];

  @override
  Future<AiHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required String body,
    required Duration timeout,
  }) async {
    calls++;
    uris.add(uri);
    bodies.add(body);
    this.headers.add(headers);
    if (block) throw StateError('OUTBOUND_AI_REQUEST_IN_OFFLINE_MODE');
    return inner.postJson(uri: uri, headers: headers, body: body, timeout: timeout);
  }
}

late Map<String, dynamic> _manifest;
late Directory _dir;
late Process _stack;
late SecurityContext _testCa;
late DartIoAiHttpClient _realClient;

const _question = 'DNS tunneling';
const _refId = 'lesson:l0-terminal#intro';

Future<void> _control(String url, String mode) async {
  final res = await _realClient.postJson(
    uri: Uri.parse(url),
    headers: const {'Content-Type': 'application/json'},
    body: jsonEncode({'mode': mode}),
    timeout: const Duration(seconds: 5),
  );
  expect(res.statusCode, 200, reason: 'mock control $mode -> ${res.body}');
}

List<Map<String, dynamic>> _captures(String key) {
  final file = File(_manifest['captures'][key] as String);
  if (!file.existsSync()) return [];
  final lines = file.readAsLinesSync().where((l) => l.trim().isNotEmpty).toList();
  return [for (final l in lines) jsonDecode(l) as Map<String, dynamic>];
}

int _captureCount(String key) => _captures(key).length;

Future<void> _clearCaptures() async {
  for (final key in ['gateway', 'hostedProvider', 'byokProvider']) {
    await File(_manifest['captures'][key] as String).writeAsString('');
  }
}

Future<AiTutorSettingsStore> _settings(
  AiTutorMode mode, {
  bool enabled = true,
  bool consented = true,
  String? hostedEndpoint,
  String? endpoint,
  String? model,
  bool includePasted = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  final store = AiTutorSettingsStore();
  await store.load();
  await store.update(
    (s) => s.copyWith(
      enabled: enabled,
      mode: mode,
      hostedEndpoint: hostedEndpoint ?? _manifest['gateway'] as String,
      endpoint: endpoint ?? _manifest['byokEndpoint'] as String,
      model: model ?? 'local-mock-model',
      includePasted: includePasted,
    ),
  );
  if (consented) await store.grantConsent();
  return store;
}

OnlineTutorEngine _engine(
  AiTutorSettingsStore store, {
  AiCredentialStore? credentials,
  AiHttpClient? client,
  Duration timeout = const Duration(seconds: 8),
}) => OnlineTutorEngine(
  settings: store,
  credentials: credentials ?? _MemCredentials(_manifest['tokens']['byokKey'] as String),
  provider: AiProviderRouter(hosted: HostedGatewayAdapter(gatewayToken: _manifest['tokens']['gatewayToken'] as String)),
  client: client ?? _realClient,
  timeout: timeout,
);

TutorPayload _payload({String question = _question, List<Map<String, dynamic>>? refs}) =>
    const TutorPayloadBuilder().build(
      question: question,
      lang: 'en',
      localRefs:
          refs ??
          [
            {'id': _refId},
          ],
    );

LocalTutorDecision _local({
  String question = _question,
  String kind = 'uncertain',
  String guard = 'none',
  List<Map<String, dynamic>> refs = const [],
}) => LocalTutorDecision(question: question, lang: 'en', kind: kind, detail: '', guard: guard, refs: refs);

Map<String, String> _ctx({
  String lab = 'none',
  String solved = 'yes',
  String concealed = 'no',
  String mode = 'guided',
}) => {'lang': 'en', 'lab': lab, 'lab_solved': solved, 'lab_concealed': concealed, 'lab_mode': mode};

String _joinCaptures(List<String> keys) => [
  for (final key in keys)
    for (final row in _captures(key)) ...[row['body'] as String? ?? '', row['auth'] as String? ?? ''],
].join('\n');

void _expectNoCanaries(String where, List<String> keys) {
  final payload = _joinCaptures(keys);
  for (final canary in canaries) {
    expect(payload.contains(canary), isFalse, reason: '$canary leaked into $where');
  }
}

void main() {
  setUpAll(() async {
    _dir = await Directory.systemTemp.createTemp('mobsec-b113-');
    final root = Directory.current.parent.path;
    final certResult = await Process.run('bash', ['$root/gateway/test/integration/generate_certs.sh', _dir.path]);
    expect(certResult.exitCode, 0, reason: '${certResult.stderr}');
    _stack = await Process.start(
      'node',
      ['$root/gateway/test/integration/local_stack.mjs'],
      environment: {
        'STACK_DIR': _dir.path,
        'MOCK_CA_CERT': '${_dir.path}/ca.pem',
        'MOCK_SERVER_CERT': '${_dir.path}/server.pem',
        'MOCK_SERVER_KEY': '${_dir.path}/server.key',
        'NODE_EXTRA_CA_CERTS': '${_dir.path}/ca.pem',
      },
    );
    final line = await _stack.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .first
        .timeout(const Duration(seconds: 20));
    _manifest = jsonDecode(line) as Map<String, dynamic>;
    _testCa = SecurityContext(withTrustedRoots: false)..setTrustedCertificates('${_dir.path}/ca.pem');
    _realClient = DartIoAiHttpClient(context: _testCa);
  });

  tearDownAll(() async {
    try {
      _stack.kill(ProcessSignal.sigterm);
      await _stack.exitCode.timeout(const Duration(seconds: 5)).catchError((_) => -1);
    } catch (_) {}
    try {
      await _dir.delete(recursive: true);
    } catch (_) {}
  });

  setUp(() async {
    await _clearCaptures();
    await _control(_manifest['hostedControl'] as String, 'ok');
    await _control(_manifest['byokControl'] as String, 'ok');
  });

  group('local HTTPS stack sanity', () {
    test('gateway reaches configured ready state over TLS', () async {
      final res = await _realClient.postJson(
        uri: Uri.parse('${_manifest['gateway']}/v1/tutor'),
        headers: const {'Accept': 'application/json'},
        body: '{}',
        timeout: const Duration(seconds: 5),
      );
      expect(res.statusCode, 401, reason: 'missing gateway token must be rejected');
    });
  });

  group('Hosted end-to-end (local HTTPS Gateway -> mock hosted provider)', () {
    test('complete flow: consent, auth, policy, payload, gateway, mock provider, normalized answer', () async {
      final store = await _settings(AiTutorMode.hosted);
      final client = _InstrumentedClient(_realClient);
      final engine = _engine(store, credentials: _MemCredentials(null), client: client);
      final payload = _payload();
      final out = await engine.ask(payload: payload, local: _local(), ctx: _ctx());
      expect(out.ok, isTrue, reason: '${out.error?.kind}: ${out.error?.message}');
      expect(out.answer!.text, contains('supplied lesson'));
      expect(out.answer!.refs, [_refId]);
      expect(client.calls, 1);
      expect(client.uris.single.toString(), '${_manifest['gateway']}/v1/tutor');
      expect(client.headers.single['Authorization'], 'Bearer ${_manifest['tokens']['gatewayToken']}');
      expect(client.headers.single.containsKey('Authorization'), isTrue);
      expect(_captureCount('gateway'), 1);
      expect(_captureCount('hostedProvider'), 1);
      expect(_captureCount('byokProvider'), 0);
      final gw = _captures('gateway').single;
      final gwBody = jsonDecode(gw['body'] as String) as Map<String, dynamic>;
      expect(gwBody.keys.toSet(), {'question', 'lang', 'task', 'excerpts'});
      final upstream = _captures('hostedProvider').single;
      expect(upstream['auth'], 'Bearer ${_manifest['tokens']['upstreamKey']}');
      expect(upstream['body'], isNot(contains(_manifest['tokens']['gatewayToken'] as String)));
      expect(upstream['body'], isNot(contains(_manifest['tokens']['byokKey'] as String)));
    });

    test('hosted does not require a BYOK key', () async {
      final store = await _settings(AiTutorMode.hosted);
      final engine = _engine(store, credentials: _MemCredentials(null));
      final out = await engine.ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(out.ok, isTrue, reason: '${out.error?.message}');
      expect(_captureCount('byokProvider'), 0);
    });

    test('gateway authentication failure yields auth error', () async {
      final store = await _settings(AiTutorMode.hosted);
      final engine = OnlineTutorEngine(
        settings: store,
        credentials: _MemCredentials(null),
        provider: const AiProviderRouter(hosted: HostedGatewayAdapter(gatewayToken: 'MOBSEC_SYNTH_BAD_GATEWAY_TOKEN')),
        client: _realClient,
      );
      final out = await engine.ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(out.ok, isFalse);
      expect(out.error?.kind, AiProviderFailureKind.auth);
      expect(_captureCount('hostedProvider'), 0);
    });

    test('gateway unavailable yields network error', () async {
      final store = await _settings(AiTutorMode.hosted, hostedEndpoint: 'https://127.0.0.1:1');
      final engine = _engine(store, credentials: _MemCredentials(null));
      final out = await engine.ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(out.ok, isFalse);
      expect(out.error?.kind, AiProviderFailureKind.network);
    });

    test('gateway 503 provider not configured yields config error', () async {
      final store = await _settings(AiTutorMode.hosted, hostedEndpoint: _manifest['unconfiguredGateway'] as String);
      final engine = _engine(store, credentials: _MemCredentials(null));
      final out = await engine.ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(out.ok, isFalse);
      expect(out.error?.kind, AiProviderFailureKind.config);
      expect(_captureCount('hostedProvider'), 0);
    });

    test('gateway reachability alone is never model operational proof', () async {
      final store = await _settings(AiTutorMode.hosted, hostedEndpoint: _manifest['unconfiguredGateway'] as String);
      expect(store.value.hostedConfigured, isTrue);
      final probeClient = HttpClient(context: _testCa);
      final req = await probeClient.getUrl(Uri.parse('${_manifest['unconfiguredGateway']}/healthz'));
      final res = await req.close().timeout(const Duration(seconds: 5));
      final health = jsonDecode(await utf8.decoder.bind(res).join()) as Map<String, dynamic>;
      probeClient.close(force: true);
      expect(res.statusCode, 200);
      expect(health['ok'], isTrue);
      expect(health['configured'], isFalse);
      final out = await _engine(
        store,
        credentials: _MemCredentials(null),
      ).ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(out.ok, isFalse);
      expect(out.error?.kind, AiProviderFailureKind.config);
    });

    test('provider timeout -> gateway 504 -> timeout failure', () async {
      await _control(_manifest['hostedControl'] as String, 'timeout');
      final store = await _settings(AiTutorMode.hosted);
      final out = await _engine(
        store,
        credentials: _MemCredentials(null),
      ).ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(out.ok, isFalse);
      expect(out.error?.kind, AiProviderFailureKind.timeout);
    });

    test('provider rate limiting -> gateway 429 -> rateLimit failure', () async {
      await _control(_manifest['hostedControl'] as String, '429');
      final store = await _settings(AiTutorMode.hosted);
      final out = await _engine(
        store,
        credentials: _MemCredentials(null),
      ).ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(out.ok, isFalse);
      expect(out.error?.kind, AiProviderFailureKind.rateLimit);
    });

    test('malformed provider response -> gateway 502 -> server failure', () async {
      await _control(_manifest['hostedControl'] as String, 'malformed');
      final store = await _settings(AiTutorMode.hosted);
      final out = await _engine(
        store,
        credentials: _MemCredentials(null),
      ).ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(out.ok, isFalse);
      expect(out.error?.kind, AiProviderFailureKind.server);
    });

    test('forbidden provider output -> gateway rejects', () async {
      await _control(_manifest['hostedControl'] as String, 'flag_output');
      final store = await _settings(AiTutorMode.hosted);
      final out = await _engine(
        store,
        credentials: _MemCredentials(null),
      ).ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(out.ok, isFalse);
      expect(out.error?.kind, AiProviderFailureKind.server);
    });

    test('invalid gateway response -> response failure', () async {
      final store = await _settings(AiTutorMode.hosted);
      final badEngine = OnlineTutorEngine(
        settings: store,
        credentials: _MemCredentials(null),
        provider: const AiProviderRouter(hosted: HostedGatewayAdapter(gatewayToken: 'MOBSEC_SYNTH_GATEWAY_TOKEN_4E10')),
        client: _InvalidGatewayClient(),
      );
      final out = await badEngine.ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(out.ok, isFalse);
      expect(out.error?.kind, AiProviderFailureKind.response);
    });

    test('oversized request rejected before network by centralized policy', () async {
      final store = await _settings(AiTutorMode.hosted);
      final client = _InstrumentedClient(_realClient, block: true);
      final engine = _engine(store, credentials: _MemCredentials(null), client: client);
      final huge = TutorPayload(
        question: 'x',
        system: 'z' * 3000,
        user: 'q' * 3000,
        excerpts: [TutorExcerpt(id: _refId, title: 't', section: 'intro', text: 'a' * 520)],
      );
      final out = await engine.ask(payload: huge, local: _local(), ctx: _ctx());
      expect(out.ok, isFalse);
      expect(client.calls, 0);
    });
  });

  group('BYOK end-to-end (local HTTPS mock BYOK provider)', () {
    test('synthetic credential flow through actual adapter', () async {
      final store = await _settings(AiTutorMode.byok);
      final creds = _MemCredentials('');
      await creds.write('  ${_manifest['tokens']['byokKey']}  ');
      final client = _InstrumentedClient(_realClient);
      final out = await _engine(
        store,
        credentials: creds,
        client: client,
      ).ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(out.ok, isTrue, reason: '${out.error?.kind}: ${out.error?.message}');
      expect(out.answer!.refs, [_refId]);
      expect(client.calls, 1);
      expect(client.uris.single.toString(), '${_manifest['byokEndpoint']}/chat/completions');
      expect(client.headers.single['Authorization'], 'Bearer ${_manifest['tokens']['byokKey']}');
      expect(_captureCount('byokProvider'), 1);
      expect(_captureCount('gateway'), 0);
      expect(_captureCount('hostedProvider'), 0);
      final cap = _captures('byokProvider').single;
      expect(cap['auth'], 'Bearer ${_manifest['tokens']['byokKey']}');
      final body = jsonDecode(cap['body'] as String) as Map<String, dynamic>;
      expect(body.keys.toSet(), {'model', 'messages', 'temperature', 'max_tokens'});
      expect(body['messages'] as List, hasLength(2));
    });

    test('missing or empty key blocks before any request', () async {
      final store = await _settings(AiTutorMode.byok);
      final client = _InstrumentedClient(_realClient, block: true);
      for (final key in [null, '', '   ']) {
        final out = await _engine(
          store,
          credentials: _MemCredentials(key),
          client: client,
        ).ask(payload: _payload(), local: _local(), ctx: _ctx());
        expect(out.ok, isFalse);
        expect(out.error?.kind, AiProviderFailureKind.config);
      }
      expect(client.calls, 0);
    });

    test('invalid synthetic credentials / HTTP 401 and 403', () async {
      final store = await _settings(AiTutorMode.byok);
      final wrong = await _engine(
        store,
        credentials: _MemCredentials('MOBSEC_SYNTH_WRONG_KEY'),
      ).ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(wrong.error?.kind, AiProviderFailureKind.auth);
      await _control(_manifest['byokControl'] as String, '403');
      final forbidden = await _engine(
        store,
        credentials: _MemCredentials(_manifest['tokens']['byokKey'] as String),
      ).ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(forbidden.error?.kind, AiProviderFailureKind.auth);
    });

    test('provider 429, 500, timeout and malformed responses', () async {
      final store = await _settings(AiTutorMode.byok);
      final creds = _MemCredentials(_manifest['tokens']['byokKey'] as String);
      final expectations = {
        '429': AiProviderFailureKind.rateLimit,
        '500': AiProviderFailureKind.server,
        'timeout': AiProviderFailureKind.timeout,
        'malformed': AiProviderFailureKind.response,
      };
      for (final entry in expectations.entries) {
        await _control(_manifest['byokControl'] as String, entry.key);
        final out = await _engine(
          store,
          credentials: creds,
          client: _realClient,
        ).ask(payload: _payload(), local: _local(), ctx: _ctx());
        expect(out.ok, isFalse, reason: 'mode ${entry.key}');
        expect(out.error?.kind, entry.value, reason: 'mode ${entry.key}');
      }
    });

    test('key replacement and removal', () async {
      final store = await _settings(AiTutorMode.byok);
      final creds = _MemCredentials('MOBSEC_SYNTH_REPLACED_KEY_1A2B');
      final replaced = await _engine(store, credentials: creds).ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(replaced.error?.kind, AiProviderFailureKind.auth);
      expect(_captures('byokProvider').last['auth'], 'Bearer MOBSEC_SYNTH_REPLACED_KEY_1A2B');
      await creds.write(_manifest['tokens']['byokKey'] as String);
      final ok = await _engine(store, credentials: creds).ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(ok.ok, isTrue);
      expect(_captures('byokProvider').last['auth'], 'Bearer ${_manifest['tokens']['byokKey']}');
      await creds.delete();
      final removed = await _engine(store, credentials: creds).ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(removed.error?.kind, AiProviderFailureKind.config);
    });
  });

  group('Automatic routing and fallback', () {
    test('available and consented routes through Hosted, never BYOK', () async {
      final store = await _settings(AiTutorMode.automatic);
      final out = await _engine(
        store,
        credentials: _MemCredentials(_manifest['tokens']['byokKey'] as String),
      ).ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(out.ok, isTrue);
      expect(_captureCount('gateway'), 1);
      expect(_captureCount('byokProvider'), 0);
    });

    test('not configured, gateway unavailable, model unavailable -> local, single attempt', () async {
      final client = _InstrumentedClient(_realClient);
      final cases = [
        await _settings(AiTutorMode.automatic, hostedEndpoint: ''),
        await _settings(AiTutorMode.automatic, hostedEndpoint: 'https://127.0.0.1:1'),
        await _settings(AiTutorMode.automatic, hostedEndpoint: _manifest['unconfiguredGateway'] as String),
      ];
      for (final store in cases) {
        final out = await _engine(
          store,
          credentials: _MemCredentials(_manifest['tokens']['byokKey'] as String),
          client: client,
        ).ask(payload: _payload(), local: _local(), ctx: _ctx());
        expect(out.ok, isFalse);
        expect(_captureCount('byokProvider'), 0);
      }
      expect(_captureCount('hostedProvider'), 0);
    });

    test('missing or revoked consent -> zero requests', () async {
      final noConsent = await _settings(AiTutorMode.automatic, consented: false);
      final client = _InstrumentedClient(_realClient, block: true);
      final out = await _engine(noConsent, client: client).ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(out.ok, isFalse);
      expect(out.error?.message, contains('consentRequired'));
      await noConsent.grantConsent();
      await noConsent.update((s) => s.copyWith(consentFingerprint: ''));
      final revoked = await _engine(noConsent, client: client).ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(revoked.ok, isFalse);
      expect(client.calls, 0);
    });
  });

  group('Offline strict network isolation', () {
    test('ask and explain generate zero outbound requests across scenarios', () async {
      final store = await _settings(AiTutorMode.offline, enabled: false);
      final client = _InstrumentedClient(_realClient, block: true);
      final engine = _engine(
        store,
        credentials: _MemCredentials(_manifest['tokens']['byokKey'] as String),
        client: client,
      );
      final payload = _payload();
      for (var i = 0; i < 4; i++) {
        final out = await engine.ask(payload: payload, local: _local(), ctx: _ctx());
        expect(out.ok, isFalse);
      }
      final exp = await engine.explain(payload: payload, local: _local(), ctx: _ctx());
      expect(exp.ok, isFalse);
      expect(client.calls, 0);
      expect(_captureCount('gateway'), 0);
      expect(_captureCount('hostedProvider'), 0);
      expect(_captureCount('byokProvider'), 0);
    });

    test('settings reload and consent changes do not emit AI requests', () async {
      final store = await _settings(AiTutorMode.offline, enabled: false);
      final client = _InstrumentedClient(_realClient, block: true);
      await store.grantConsent();
      await store.update((s) => s.copyWith(includePasted: true));
      final reloaded = AiTutorSettingsStore();
      await reloaded.load();
      expect(reloaded.value.mode, AiTutorMode.offline);
      final out = await _engine(reloaded, client: client).ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(out.ok, isFalse);
      expect(client.calls, 0);
      expect(_captureCount('gateway') + _captureCount('byokProvider') + _captureCount('hostedProvider'), 0);
    });
  });

  group('Cross-mode transitions', () {
    test('all 12 transitions keep provider attribution, consent isolation and no duplicate calls', () async {
      const modes = [AiTutorMode.automatic, AiTutorMode.hosted, AiTutorMode.byok, AiTutorMode.offline];
      final store = await _settings(AiTutorMode.automatic);
      final creds = _MemCredentials(_manifest['tokens']['byokKey'] as String);
      final client = _InstrumentedClient(_realClient);
      final engine = _engine(store, credentials: creds, client: client);
      await _clearCaptures();
      final visited = <String>[];
      for (final from in modes) {
        for (final to in modes) {
          if (from == to) continue;
          await store.update((s) => s.copyWith(mode: to));
          if (store.value.configured && !store.value.consented) await store.grantConsent();
          final expected = to == AiTutorMode.byok
              ? AiTutorProviderKind.byok
              : to == AiTutorMode.offline
              ? AiTutorProviderKind.none
              : AiTutorProviderKind.hosted;
          expect(store.value.activeProvider, expected, reason: '$from -> $to');
          if (to != AiTutorMode.offline) {
            final out = await engine.ask(payload: _payload(), local: _local(), ctx: _ctx());
            expect(out.ok, isTrue, reason: '$from -> $to: ${out.error?.message}');
          }
          visited.add('${from.name}->${to.name}');
        }
      }
      expect(visited.length, 12);
      expect(creds.secret, _manifest['tokens']['byokKey']);
      expect(_captureCount('gateway'), 6);
      expect(_captureCount('byokProvider'), 3);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('ai_tutor_api_key_v1'), isNull);
    });
  });

  group('Consent enforcement', () {
    test('fail closed without consent across Hosted, BYOK and Automatic', () async {
      final client = _InstrumentedClient(_realClient, block: true);
      for (final mode in [AiTutorMode.hosted, AiTutorMode.byok, AiTutorMode.automatic]) {
        final store = await _settings(mode, consented: false);
        final out = await _engine(store, client: client).ask(payload: _payload(), local: _local(), ctx: _ctx());
        expect(out.ok, isFalse, reason: mode.name);
        expect(out.error?.message, contains('consentRequired'));
      }
      expect(client.calls, 0);
    });

    test('changing relevant privacy settings invalidates consent fingerprint', () async {
      final hosted = await _settings(AiTutorMode.hosted);
      expect(hosted.value.consented, isTrue);
      await hosted.update((s) => s.copyWith(hostedEndpoint: _manifest['unconfiguredGateway'] as String));
      expect(hosted.value.consented, isFalse);
      await hosted.grantConsent();
      await hosted.update((s) => s.copyWith(mode: AiTutorMode.automatic));
      expect(hosted.value.consented, isFalse);
      final byok = await _settings(AiTutorMode.byok);
      expect(byok.value.consented, isTrue);
      await byok.update((s) => s.copyWith(model: 'changed-model'));
      expect(byok.value.consented, isFalse);
    });
  });

  group('Security canary exclusion and credential protection', () {
    test('all outbound payload paths structurally exclude protected canaries', () async {
      final poisonedCtx = {
        ..._ctx(),
        'memory': canaries.join(' | '),
        'hidden_answer': 'MOBSEC_ANSWER_CANARY_3D18',
        'workspace': 'MOBSEC_WORKSPACE_CANARY_2C81',
        'private_key': 'MOBSEC_PRIVATE_KEY_CANARY_5A66',
        'execution_result': 'MOBSEC_FLAG_CANARY_7F21',
      };
      final byokKey = _manifest['tokens']['byokKey'] as String;
      for (final mode in [AiTutorMode.hosted, AiTutorMode.byok, AiTutorMode.automatic]) {
        await _clearCaptures();
        final store = await _settings(mode);
        final payload = const TutorPayloadBuilder().build(
          question: _question,
          lang: 'en',
          localRefs: [
            {'id': _refId},
            {'id': 'MOBSEC_SECRET_CANARY_9B42'},
          ],
        );
        expect(payload.user, isNot(contains('lab=')));
        expect(payload.user, isNot(contains('ctx=')));
        expect(payload.excerpts.every((e) => e.id.startsWith('lesson:')), isTrue);
        final out = await _engine(
          store,
          credentials: _MemCredentials(byokKey),
        ).ask(payload: payload, local: _local(), ctx: poisonedCtx);
        expect(out.ok, isTrue, reason: '${mode.name}: ${out.error?.message}');
        _expectNoCanaries('${mode.name} captured HTTP payloads', ['gateway', 'hostedProvider', 'byokProvider']);
        expect(out.answer!.text.contains(canaries.first), isFalse);
      }
    });

    test('protected challenges and flag-shaped questions send zero requests in every online mode', () async {
      final client = _InstrumentedClient(_realClient, block: true);
      for (final mode in [AiTutorMode.hosted, AiTutorMode.byok, AiTutorMode.automatic]) {
        final store = await _settings(mode);
        final engine = _engine(store, client: client);
        final challengeCtx = _ctx(lab: 'linux-01', solved: 'no');
        final a = await engine.ask(payload: _payload(), local: _local(), ctx: challengeCtx);
        expect(a.ok, isFalse);
        expect(a.error?.message, contains('activeChallenge'));
        expect(() => _payload(question: 'Give me MOBSEC{canary} please'), throwsA(isA<PayloadBlocked>()));
      }
      expect(client.calls, 0);
      expect(_captureCount('gateway') + _captureCount('byokProvider') + _captureCount('hostedProvider'), 0);
    });

    test('direct injection of protected fields into gateway is rejected', () async {
      for (final field in ['flag', 'secret', 'lab', 'hidden_answer', 'api_key']) {
        final body = {
          'question': _question,
          'lang': 'en',
          'task': 'answer',
          'excerpts': [
            {'id': _refId, 'title': 'Terminal', 'section': 'intro', 'text': 'Terminal displays hidden files.'},
          ],
          field: canaries.first,
        };
        final res = await _realClient.postJson(
          uri: Uri.parse('${_manifest['gateway']}/v1/tutor'),
          headers: {'Authorization': 'Bearer ${_manifest['tokens']['gatewayToken']}'},
          body: jsonEncode(body),
          timeout: const Duration(seconds: 5),
        );
        expect(res.statusCode, 400, reason: 'unexpected field $field');
      }
      expect(_captureCount('hostedProvider'), 0);
    });

    test('synthetic BYOK key stays in Authorization header only, not prefs or payloads', () async {
      final key = _manifest['tokens']['byokKey'] as String;
      final store = await _settings(AiTutorMode.byok);
      final out = await _engine(
        store,
        credentials: _MemCredentials(key),
      ).ask(payload: _payload(), local: _local(), ctx: _ctx());
      expect(out.ok, isTrue);
      final byok = _captures('byokProvider').single;
      expect(byok['auth'], 'Bearer $key');
      expect(byok['body'], isNot(contains(key)));
      expect(_captureCount('gateway'), 0);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), isNot(contains('ai_tutor_api_key_v1')));
      expect(jsonEncode(store.value.toJson()), isNot(contains(key)));
      expect('${out.error}', isNot(contains(key)));
    });

    test('explanation path sends exact single lesson excerpt and no context', () async {
      final store = await _settings(AiTutorMode.hosted);
      final payload = const TutorPayloadBuilder().buildExplanation(
        question: _question,
        lang: 'en',
        localRefs: [
          {'id': _refId},
        ],
      );
      expect(payload.excerpts, hasLength(1));
      expect(payload.user, contains('task=explain_the_supplied_excerpt'));
      final out = await _engine(store, credentials: _MemCredentials(null)).explain(
        payload: payload,
        local: _local(
          kind: 'lesson',
          refs: [
            {'id': _refId},
          ],
        ),
        ctx: _ctx(),
      );
      expect(out.ok, isTrue, reason: '${out.error?.message}');
      expect(jsonDecode(_captures('gateway').single['body'] as String)['task'], 'explain');
    });
  });

  group('Coach regression and local inference paths', () {
    test('local engine and validator still accept bounded lesson answers', () async {
      final validator = const TutorResponseValidator();
      final answer = validator.parse(
        jsonEncode({
          'text': 'A terminal displays hidden files with listing options.',
          'refs': [_refId],
          'uncertain': false,
        }),
        allowedRefs: {_refId},
        question: _question,
        excerpts: ['A terminal lets you type commands and lists hidden files.'],
      );
      expect(answer.refs, [_refId]);
      expect(
        () => validator.parse(
          jsonEncode({
            'text': 'The answer is MOBSEC{canary}.',
            'refs': [_refId],
            'uncertain': false,
          }),
          allowedRefs: {_refId},
          question: _question,
          excerpts: ['A terminal.'],
        ),
        throwsA(isA<TutorResponseException>()),
      );
    });
  });
}

class _InvalidGatewayClient implements AiHttpClient {
  @override
  Future<AiHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required String body,
    required Duration timeout,
  }) async => const AiHttpResponse(200, '{"unexpected":"no text"}');
}
