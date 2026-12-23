import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class AiCredentialStore {
  Future<String?> read();
  Future<void> write(String secret);
  Future<void> delete();
}

class SecureAiCredentialStore implements AiCredentialStore {
  static const _key = 'ai_tutor_api_key_v1';
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  const SecureAiCredentialStore();

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String secret) => _storage.write(key: _key, value: secret.trim());

  @override
  Future<void> delete() => _storage.delete(key: _key);
}
