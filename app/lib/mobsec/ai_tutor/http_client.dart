import 'dart:convert';
import 'dart:io';

import 'models.dart';

class DartIoAiHttpClient implements AiHttpClient {
  DartIoAiHttpClient({SecurityContext? context}) : _client = HttpClient(context: context);

  final HttpClient _client;

  @override
  Future<AiHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required String body,
    required Duration timeout,
  }) async {
    final request = await _client.postUrl(uri).timeout(timeout);
    request.followRedirects = false;
    request.maxRedirects = 0;
    headers.forEach(request.headers.set);
    request.headers.contentType = ContentType.json;
    final bytes = utf8.encode(body);
    request.contentLength = bytes.length;
    request.add(bytes);
    final response = await request.close().timeout(timeout);
    final text = await utf8.decoder.bind(response).join();
    return AiHttpResponse(response.statusCode, text);
  }
}
