/// What a remote build may upload, and how artifacts may come back (Batch 11).
///
/// Excluded by name: generated output, caches, VCS data, and anything that is or may hold a
/// credential (keystores, signing keys, .env files, SSH keys, Gradle/Flutter key and local
/// properties). Excluded by content: text files that look like they contain a secret. The content
/// check is a heuristic: it catches common formats, it cannot guarantee that nothing sensitive is
/// left, which is why first uploads to a host need the user's consent and list what was withheld.
library;

const _excludedDirs = {
  '.git', '.hg', '.svn', 'build', '.dart_tool', '.gradle', '.idea', '.vscode', 'node_modules', '.venv', 'venv', '__pycache__',
  'target', 'dist', '.next', '.cxx', '.externalNativeBuild', 'Pods', 'DerivedData', '.mobsec-build', '.pub-cache', '.cache',
};

const _excludedNames = {
  '.env', 'key.properties', 'local.properties', 'keystore.properties', 'google-services.json', 'GoogleService-Info.plist',
  'id_rsa', 'id_ed25519', 'id_ecdsa', 'id_dsa', 'credentials', 'credentials.json', '.npmrc', '.pypirc', '.netrc', 'secrets.json',
};

const _excludedExt = {'.jks', '.keystore', '.p12', '.pfx', '.pem', '.key', '.mobileprovision', '.p8', '.cer', '.der', '.apk', '.aab', '.ipa'};

/// Why a project path must not be uploaded, or null if it may.
String? excludedByName(String rel) {
  final parts = rel.split('/');
  for (final d in parts.take(parts.length - 1)) {
    if (_excludedDirs.contains(d)) return 'generated or cache folder';
  }
  final name = parts.last;
  if (_excludedDirs.contains(name)) return 'generated or cache folder';
  if (rel == '.mobcode/env' || rel.startsWith('.mobcode/')) return 'MOBSEC project settings (may hold secrets)';
  if (_excludedNames.contains(name) || name.startsWith('.env.') || name.startsWith('id_rsa') || name.startsWith('id_ed25519')) return 'may hold credentials';
  final dot = name.lastIndexOf('.');
  if (dot > 0 && _excludedExt.contains(name.substring(dot).toLowerCase())) return 'key, certificate or build output';
  return null;
}

final _secretPatterns = <(String, RegExp)>[
  ('private key', RegExp(r'-----BEGIN [A-Z ]*PRIVATE KEY-----')),
  ('cloud access key', RegExp(r'\b(AKIA|ASIA)[0-9A-Z]{16}\b')),
  ('GitHub token', RegExp(r'\bgh[pousr]_[A-Za-z0-9]{30,}\b')),
  ('Google API key', RegExp(r'\bAIza[0-9A-Za-z_\-]{35}\b')),
  ('Slack token', RegExp(r'\bxox[abprs]-[A-Za-z0-9-]{10,}')),
  // A quoted literal, or the whole value of a properties/YAML/.env line; never a code expression
  // such as `password = TextEditingController()`.
  ('password or secret value', RegExp(r'''\b(store_?password|key_?password|password|passwd|secret|api_?key|access_?token)["']?\s*[:=]\s*["'][^"'\s$<{]{6,}["']''', caseSensitive: false)),
  ('password or secret value', RegExp(r'''^\s*(store_?password|key_?password|password|passwd|secret|api_?key|access_?token)\s*[:=]\s*[^\s"'$<{(]{6,}\s*$''', caseSensitive: false, multiLine: true)),
];

/// The kind of secret a text file seems to hold, or null.
String? secretIn(String text) {
  for (final (label, re) in _secretPatterns) {
    if (re.hasMatch(text)) return label;
  }
  return null;
}

/// A relative path that stays inside its root: no absolute path, no `..`, no backslash tricks,
/// no control characters. Used for uploads and for every artifact coming back.
bool safeRelative(String rel) {
  if (rel.isEmpty || rel.startsWith('/') || rel.startsWith('~') || rel.contains('\\') || rel.contains('\u0000')) return false;
  if (RegExp(r'[\x00-\x1f]').hasMatch(rel)) return false;
  for (final p in rel.split('/')) {
    if (p == '..' || p.isEmpty) return false;
  }
  return true;
}

/// Single-quoted POSIX shell word: safe for any project-derived string.
String shq(String s) => "'${s.replaceAll("'", r"'\''")}'";

/// Checks an artifact's bytes: not empty, and the structure its kind requires.
/// [head] is the file's first bytes, [names] the entries when it is a zip.
String? artifactProblem(String kind, int size, List<int> head, {Iterable<String> names = const []}) {
  if (size <= 0) return 'empty file';
  bool zip() => head.length >= 4 && head[0] == 0x50 && head[1] == 0x4b && head[2] == 3 && head[3] == 4;
  switch (kind) {
    case 'apk':
      if (!zip()) return 'not a zip archive (APK)';
      if (!names.contains('AndroidManifest.xml')) return 'no AndroidManifest.xml (not an APK)';
      if (!names.any((n) => n.startsWith('classes') && n.endsWith('.dex'))) return 'no classes.dex (not an APK)';
      return null;
    case 'aab':
      if (!zip()) return 'not a zip archive (AAB)';
      if (!names.contains('base/manifest/AndroidManifest.xml')) return 'no base/manifest/AndroidManifest.xml (not an App Bundle)';
      return null;
    case 'elf':
      if (head.length < 4 || head[0] != 0x7f || head[1] != 0x45 || head[2] != 0x4c || head[3] != 0x46) return 'not an ELF executable';
      return null;
    default:
      return null;
  }
}
