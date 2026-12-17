import 'package:flutter/services.dart' show rootBundle;

import '../linuxenv/linux_env.dart';

/// One toolbox entry (assets/mobsec/tools.tsv, built from Alpine 3.24 aarch64's package index).
class Tool {
  final String id, package, version, sizeMb, category, example;
  final bool available, offensive;
  const Tool(this.id, this.package, this.available, this.version, this.sizeMb, this.category, this.offensive, this.example);
}

/// The toolbox catalogue, and what is installed in the built-in Linux.
class Toolbox {
  Toolbox._();
  static final instance = Toolbox._();

  List<Tool> tools = [];

  /// Every tool a lab needs, plus the everyday ones: installed in one go from the Toolbox.
  static const starterKit = ['curl', 'nmap', 'nc', 'python3', 'john', 'hydra', 'ffuf', 'tcpdump', 'strings', 'xxd', 'file',
    'unzip', 'zip', 'jq', 'exiftool', 'dig', 'ip', 'git'];

  Future<void> load() async {
    if (tools.isNotEmpty) return;
    final lines = (await rootBundle.loadString('assets/mobsec/tools.tsv')).split('\n').skip(1);
    tools = [
      for (final l in lines)
        if (l.trim().isNotEmpty)
          (() {
            final c = l.split('\t');
            return Tool(c[0], c[1], c[2] == 'yes', c[3], c[4], c[5], c[6] == 'yes', c[7]);
          })(),
    ];
  }

  Tool? byName(String name) {
    final n = name.trim().toLowerCase();
    for (final t in tools) {
      if (t.id == n || t.package == n) return t;
    }
    return null;
  }

  /// Commands present in the built-in Linux, among the catalogue (one shell call).
  Future<Set<String>> installed() async {
    final env = LinuxEnv.instance;
    if (!env.isReady) return {};
    final ids = tools.map((t) => t.id).join(' ');
    final r = await env.run('for c in $ids; do command -v "\$c" >/dev/null 2>&1 && echo "\$c"; done');
    return (r.stdout as String).split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toSet();
  }

  /// Installs several catalogue tools in one apk call, then checks each command exists.
  Future<(bool, String)> installMany(List<String> names) async {
    final env = LinuxEnv.instance;
    if (!env.isReady) return (false, 'Linux is not installed yet.');
    final ts = names.map(byName).whereType<Tool>().where((t) => t.available).toList();
    if (ts.isEmpty) return (true, '');
    final r = await env.run('apk add --no-progress ${ts.map((t) => t.package).toSet().join(' ')} 2>&1');
    final have = await installed();
    final missing = ts.where((t) => !have.contains(t.id)).map((t) => t.id).toList();
    return (missing.isEmpty, missing.isEmpty ? '' : 'Still missing: ${missing.join(', ')}\n${r.stdout}${r.stderr}'.trim());
  }

  /// Installs a catalogue package with Alpine's package manager, then checks the command exists.
  /// Returns (ok, output). Only packages the catalogue marks as available are accepted.
  Future<(bool, String)> install(Tool t) async {
    if (!t.available) return (false, '${t.id} is not available for this phone.');
    final env = LinuxEnv.instance;
    if (!env.isReady) return (false, 'Linux is not installed yet.');
    final r = await env.run('apk add --no-progress ${t.package} 2>&1');
    final check = await env.run('command -v ${t.id}');
    final ok = (check.exitCode == 0);
    return (ok, '${r.stdout}${r.stderr}'.trim());
  }
}
