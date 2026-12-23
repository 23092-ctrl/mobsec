import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'models.dart';
import 'settings_store.dart';

class ProviderCompletion {
  final String text;
  final Map<String, dynamic>? usage;
  final String? providerLabel;
  final String? modelLabel;

  const ProviderCompletion(this.text, this.usage, {this.providerLabel, this.modelLabel});
}

abstract class AiProviderAdapter {
  const AiProviderAdapter();

  Future<ProviderCompletion> complete({
    required AiTutorSettings settings,
    required String apiKey,
    required TutorPayload payload,
    required AiHttpClient client,
    required Duration timeout,
  });
}

class OpenAiCompatibleAdapter extends AiProviderAdapter {
  const OpenAiCompatibleAdapter();

  @override
  Future<ProviderCompletion> complete({
    required AiTutorSettings settings,
    required String apiKey,
    required TutorPayload payload,
    required AiHttpClient client,
    required Duration timeout,
  }) async {
    if (settings.activeProvider != AiTutorProviderKind.byok || !settings.byokConfigured || apiKey.trim().isEmpty) {
      throw const AiTutorException(AiProviderFailureKind.config, 'AI tutor is not configured.');
    }
    final body = jsonEncode({
      'model': settings.model.trim(),
      'messages': [
        {'role': 'system', 'content': payload.system},
        {'role': 'user', 'content': payload.user},
      ],
      'temperature': 0.2,
      'max_tokens': 700,
    });
    AiHttpResponse response;
    try {
      response = await client.postJson(
        uri: settings.byokChatCompletionsUri()!,
        headers: {'Authorization': 'Bearer ${apiKey.trim()}', 'Accept': 'application/json'},
        body: body,
        timeout: timeout,
      );
    } on TimeoutException {
      throw const AiTutorException(AiProviderFailureKind.timeout, 'The AI provider took too long to answer.');
    } on SocketException {
      throw const AiTutorException(AiProviderFailureKind.network, 'No network connection to the AI provider.');
    } on HttpException {
      throw const AiTutorException(AiProviderFailureKind.network, 'The AI provider could not be reached.');
    }
    if (response.statusCode != 200) {
      throw AiTutorException(
        _statusFailure(response.statusCode, response.body),
        _statusMessage(response.statusCode),
        providerDetail: AiTutorException.detailFrom(response.body),
      );
    }
    try {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final choices = decoded['choices'] as List?;
      final content = (choices?.firstOrNull as Map?)?['message']?['content'];
      if (content is! String || content.trim().isEmpty) {
        throw const AiTutorException(AiProviderFailureKind.response, 'The AI provider returned no answer text.');
      }
      return ProviderCompletion(
        content,
        decoded['usage'] as Map<String, dynamic>?,
        providerLabel: 'byok',
        modelLabel: settings.model.trim(),
      );
    } on AiTutorException {
      rethrow;
    } catch (_) {
      throw const AiTutorException(AiProviderFailureKind.response, 'The AI provider returned an unexpected response.');
    }
  }

  AiProviderFailureKind _statusFailure(int status, String body) {
    final lower = body.toLowerCase();
    if (status == 401 || status == 403) return AiProviderFailureKind.auth;
    if (status == 402) return AiProviderFailureKind.credit;
    if (status == 429) return AiProviderFailureKind.rateLimit;
    if (status == 408 || status == 504) return AiProviderFailureKind.timeout;
    if (status == 400 || status == 404) {
      if (lower.contains('model')) return AiProviderFailureKind.model;
      if (lower.contains('context') || lower.contains('length') || lower.contains('token'))
        return AiProviderFailureKind.contextLength;
    }
    if (status >= 500) return AiProviderFailureKind.server;
    return AiProviderFailureKind.response;
  }

  String _statusMessage(int status) => switch (status) {
    401 || 403 => 'The AI provider rejected the API key.',
    402 => 'The AI provider account has no credit left.',
    429 => 'The AI provider rate limit was reached.',
    408 || 504 => 'The AI provider took too long to answer.',
    400 || 404 => 'The AI provider rejected this model or request.',
    >= 500 => 'The AI provider had a server error.',
    _ => 'The AI provider rejected the request.',
  };
}

class HostedGatewayAdapter extends AiProviderAdapter {
  final String gatewayToken;

  const HostedGatewayAdapter({this.gatewayToken = AiTutorSettings.defaultHostedToken});

  @override
  Future<ProviderCompletion> complete({
    required AiTutorSettings settings,
    required String apiKey,
    required TutorPayload payload,
    required AiHttpClient client,
    required Duration timeout,
  }) async {
    final uri = AiTutorSettings.hostedTutorUri(settings.hostedEndpoint);
    if (settings.activeProvider != AiTutorProviderKind.hosted || uri == null) {
      throw const AiTutorException(AiProviderFailureKind.config, 'Hosted AI tutor is not configured.');
    }
    final body = jsonEncode({
      'question': payload.question,
      'lang': payload.lang,
      'task': payload.user.contains('task=explain_the_supplied_excerpt') ? 'explain' : payload.task,
      'excerpts': [for (final e in payload.excerpts) e.toJson()],
    });
    final token = gatewayToken.trim();
    final headers = {'Accept': 'application/json', if (token.isNotEmpty) 'Authorization': 'Bearer $token'};
    AiHttpResponse response;
    try {
      response = await client.postJson(uri: uri, headers: headers, body: body, timeout: timeout);
    } on TimeoutException {
      throw const AiTutorException(AiProviderFailureKind.timeout, 'The hosted AI tutor took too long to answer.');
    } on SocketException {
      throw const AiTutorException(AiProviderFailureKind.network, 'No network connection to the hosted AI tutor.');
    } on HttpException {
      throw const AiTutorException(AiProviderFailureKind.network, 'The hosted AI tutor could not be reached.');
    }
    if (response.statusCode != 200) {
      throw AiTutorException(
        _statusFailure(response.statusCode, response.body),
        _statusMessage(response.statusCode),
        providerDetail: AiTutorException.detailFrom(response.body),
      );
    }
    try {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      // Gateway returns normalized {text, refs, uncertain,...}. Pass as JSON text to the existing validator.
      if (decoded['text'] is! String) {
        throw const AiTutorException(
          AiProviderFailureKind.response,
          'The hosted AI tutor returned an unexpected response.',
        );
      }
      return ProviderCompletion(
        jsonEncode({
          'text': decoded['text'],
          'refs': decoded['refs'] ?? const <String>[],
          'uncertain': decoded['uncertain'] == true,
        }),
        null,
        providerLabel: 'hosted',
        modelLabel: decoded['model'] as String?,
      );
    } on AiTutorException {
      rethrow;
    } catch (_) {
      throw const AiTutorException(
        AiProviderFailureKind.response,
        'The hosted AI tutor returned an unexpected response.',
      );
    }
  }

  AiProviderFailureKind _statusFailure(int status, String body) {
    final lower = body.toLowerCase();
    if (status == 401 || status == 403) return AiProviderFailureKind.auth;
    if (status == 429) return AiProviderFailureKind.rateLimit;
    if (status == 503) {
      if (lower.contains('not_configured') ||
          lower.contains('upstream_key_not_configured') ||
          lower.contains('upstream_not_configured')) {
        return AiProviderFailureKind.config;
      }
      return AiProviderFailureKind.server;
    }
    if (status == 408 || status == 504) return AiProviderFailureKind.timeout;
    if (status >= 500) return AiProviderFailureKind.server;
    if (lower.contains('model')) return AiProviderFailureKind.model;
    return AiProviderFailureKind.response;
  }

  String _statusMessage(int status) => switch (status) {
    401 || 403 => 'The hosted AI tutor rejected this request.',
    429 => 'The hosted AI tutor rate limit was reached.',
    503 => 'The hosted AI tutor is not available right now.',
    408 || 504 => 'The hosted AI tutor took too long to answer.',
    >= 500 => 'The hosted AI tutor had a server error.',
    _ => 'The hosted AI tutor rejected the request.',
  };
}

class AiProviderRouter extends AiProviderAdapter {
  final OpenAiCompatibleAdapter byok;
  final HostedGatewayAdapter hosted;
  const AiProviderRouter({this.byok = const OpenAiCompatibleAdapter(), this.hosted = const HostedGatewayAdapter()});

  @override
  Future<ProviderCompletion> complete({
    required AiTutorSettings settings,
    required String apiKey,
    required TutorPayload payload,
    required AiHttpClient client,
    required Duration timeout,
  }) {
    return switch (settings.activeProvider) {
      AiTutorProviderKind.hosted => hosted.complete(
        settings: settings,
        apiKey: apiKey,
        payload: payload,
        client: client,
        timeout: timeout,
      ),
      AiTutorProviderKind.byok => byok.complete(
        settings: settings,
        apiKey: apiKey,
        payload: payload,
        client: client,
        timeout: timeout,
      ),
      AiTutorProviderKind.none => throw const AiTutorException(
        AiProviderFailureKind.config,
        'AI tutor is not configured.',
      ),
    };
  }
}
