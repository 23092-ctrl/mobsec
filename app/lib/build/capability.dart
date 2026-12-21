/// Build-host capability detection (Batch 11): one POSIX sh script, run on the phone's Linux or
/// over SSH, that reports the host and *executes* each tool. A tool counts as available only if
/// running it succeeded; otherwise the failure says why (missing, wrong architecture, missing
/// shared library, not executable, timed out, failing).
library;

import 'build_target.dart';

enum ToolState { ok, missing, wrongArch, missingLibrary, notExecutable, timeout, failing }

class ToolStatus {
  final ToolState state;
  final String path;
  final String detail; // version line when ok, error excerpt otherwise
  const ToolStatus(this.state, {this.path = '', this.detail = ''});
  bool get ok => state == ToolState.ok;
}

class HostCapabilities {
  final String os; // Linux, Darwin, Windows_NT/MINGW…, '' if unknown
  final String arch; // uname -m
  final String libc; // glibc, musl, darwin, unknown
  final String distro; // e.g. "Alpine Linux v3.24"
  final int diskFreeMb; // in the build directory, -1 if unknown
  final String androidSdk; // path with platforms/ and build-tools/, '' if none
  final Map<String, ToolStatus> tools;
  final DateTime at;
  const HostCapabilities({
    required this.os,
    required this.arch,
    required this.libc,
    required this.distro,
    required this.diskFreeMb,
    required this.androidSdk,
    required this.tools,
    required this.at,
  });

  HostOs get hostOs {
    final o = os.toLowerCase();
    if (o.startsWith('linux')) return HostOs.linux;
    if (o.startsWith('darwin')) return HostOs.macos;
    if (o.contains('mingw') || o.contains('msys') || o.contains('cygwin') || o.contains('windows')) return HostOs.windows;
    return HostOs.any;
  }

  ToolStatus tool(String id) => tools[id] ?? const ToolStatus(ToolState.missing);
}

/// Why a target cannot be built on a host, in user terms; empty when it can.
List<String> missingFor(BuildTarget t, HostCapabilities h) {
  final out = <String>[];
  if (t.os != HostOs.any && h.hostOs != t.os) {
    out.add('needs ${switch (t.os) { HostOs.macos => 'macOS', HostOs.windows => 'Windows', HostOs.linux => 'Linux', HostOs.any => '' }} (this host: ${h.os.isEmpty ? 'unknown' : h.os})');
  }
  for (final r in t.tools) {
    final s = h.tool(r.id);
    if (s.ok) continue;
    out.add('${r.label}: ${switch (s.state) {
      ToolState.missing => 'not installed',
      ToolState.wrongArch => 'installed for another processor (${h.arch})',
      ToolState.missingLibrary => 'installed but a shared library is missing (${h.libc})',
      ToolState.notExecutable => 'installed but not executable',
      ToolState.timeout => 'did not answer in time',
      ToolState.failing => 'installed but failing${s.detail.isEmpty ? '' : ': ${s.detail.length > 80 ? '${s.detail.substring(0, 80)}…' : s.detail}'}',
      ToolState.ok => '',
    }}');
  }
  if (t.androidSdk && h.androidSdk.isEmpty) out.add('Android SDK: not found (ANDROID_HOME or ANDROID_SDK_ROOT with platforms/ and build-tools/)');
  return out;
}

/// The version argument each tool answers to.
const _versionArgs = {
  'flutter': '--version',
  'java': '-version',
  'node': '--version',
  'npm': '--version',
  'cc': '--version',
  'cmake': '--version',
  'cargo': '--version',
  'go': 'version',
  'xcodebuild': '-version',
};

/// The probe. Lines: `H|key|value` for the host, `T|id|path|exit|first output line`.
String probeScript([List<ToolReq> tools = allTools]) {
  final b = StringBuffer()
    ..writeln('echo "H|os|\$(uname -s 2>/dev/null)"')
    ..writeln('echo "H|arch|\$(uname -m 2>/dev/null)"')
    ..writeln('if [ -f /etc/os-release ]; then echo "H|distro|\$(. /etc/os-release; echo "\$PRETTY_NAME")"; '
        'elif command -v sw_vers >/dev/null 2>&1; then echo "H|distro|macOS \$(sw_vers -productVersion)"; fi')
    ..writeln('if ldd --version 2>&1 | grep -qi musl || [ -e /lib/ld-musl-*.so.1 ] 2>/dev/null; then echo "H|libc|musl"; '
        'elif ldd --version 2>&1 | grep -qiE "glibc|gnu libc"; then echo "H|libc|glibc"; '
        'elif [ "\$(uname -s)" = Darwin ]; then echo "H|libc|darwin"; else echo "H|libc|unknown"; fi')
    ..writeln('echo "H|disk|\$(df -Pk . 2>/dev/null | awk \'NR==2{print \$4}\')"')
    ..writeln('for d in "\$ANDROID_HOME" "\$ANDROID_SDK_ROOT" "\$HOME/Android/Sdk" "\$HOME/Android" "\$HOME/Library/Android/sdk"; do '
        '[ -n "\$d" ] && [ -d "\$d/platforms" ] && [ -d "\$d/build-tools" ] && { echo "H|android_sdk|\$d"; break; }; done')
    ..writeln('T=""; command -v timeout >/dev/null 2>&1 && T="timeout 30"')
    ..writeln('F=\$(mktemp 2>/dev/null || echo /tmp/mobsec-probe.\$\$); trap \'rm -f "\$F"\' EXIT');
  for (final t in tools) {
    final arg = _versionArgs[t.id] ?? '--version';
    // Output goes through a file, not a pipe: a tool that leaves a background child holding the
    // pipe (an update notifier, a daemon) would otherwise make the probe wait for it.
    b.writeln('p=\$(command -v ${t.id} 2>/dev/null); if [ -z "\$p" ]; then echo "T|${t.id}||-1|"; else '
        '\$T "\$p" $arg >"\$F" 2>&1 </dev/null; e=\$?; echo "T|${t.id}|\$p|\$e|\$(grep -v "^\\s*\$" "\$F" | head -n 1 | tr "|" "/")"; fi');
  }
  return b.toString();
}

/// Classifies one tool from its probe line.
ToolStatus classify(String path, int exit, String out) {
  if (path.isEmpty) return const ToolStatus(ToolState.missing);
  final o = out.toLowerCase();
  if (o.contains('exec format error') || o.contains('cannot execute binary file')) return ToolStatus(ToolState.wrongArch, path: path, detail: out);
  if (o.contains('error while loading shared libraries') || o.contains('error loading shared library') ||
      (exit == 127 && o.contains('not found'))) {
    return ToolStatus(ToolState.missingLibrary, path: path, detail: out);
  }
  if (exit == 124) return ToolStatus(ToolState.timeout, path: path, detail: out);
  if (exit == 126 || o.contains('permission denied')) return ToolStatus(ToolState.notExecutable, path: path, detail: out);
  if (exit == 0) return ToolStatus(ToolState.ok, path: path, detail: out);
  return ToolStatus(ToolState.failing, path: path, detail: out);
}

HostCapabilities parseProbe(String output, {DateTime? at}) {
  final h = <String, String>{};
  final tools = <String, ToolStatus>{};
  for (final raw in output.split('\n')) {
    final line = raw.replaceAll('\r', '');
    if (line.startsWith('H|')) {
      final parts = line.split('|');
      if (parts.length >= 3) h[parts[1]] = parts.sublist(2).join('|').trim();
    } else if (line.startsWith('T|')) {
      final parts = line.split('|');
      if (parts.length >= 5) {
        tools[parts[1]] = classify(parts[2].trim(), int.tryParse(parts[3].trim()) ?? -1, parts.sublist(4).join('|').trim());
      }
    }
  }
  return HostCapabilities(
    os: h['os'] ?? '',
    arch: h['arch'] ?? '',
    libc: h['libc'] ?? 'unknown',
    distro: h['distro'] ?? '',
    diskFreeMb: ((int.tryParse(h['disk'] ?? '') ?? -1024) / 1024).round(),
    androidSdk: h['android_sdk'] ?? '',
    tools: tools,
    at: at ?? DateTime.now(),
  );
}
