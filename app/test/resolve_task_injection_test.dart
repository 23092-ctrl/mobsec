import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobcode/plugins/plugin.dart';
import 'package:mobcode/plugins/registry.dart';

/// A file name is user data: whatever it contains, the resolved command must run it as one
/// argument, never as shell code (security audit, Dec 2026).
void main() {
  test('hostile file names are passed as data, not executed', () async {
    final dir = await Directory.systemTemp.createTemp('inject');
    addTearDown(() => dir.delete(recursive: true));
    for (final name in [
      "a'; touch PWNED1; echo '.py",
      r'b$(touch PWNED2).py',
      'c`touch PWNED3`.py',
      'd"; touch PWNED4; ".py',
      'e\ntouch PWNED5\n.py',
      "f'\"\$HOME.py",
    ]) {
      final file = '${dir.path}/$name';
      const t = TaskSpec(id: 'run', label: 'Run', command: r'printf "%s|%s|%s" ${file} ${fileBasename} ${fileStem}', scope: 'file');
      final r = resolveTask('python', t, dir.path, file);
      final out = await Process.run('sh', ['-c', r.command], workingDirectory: dir.path);
      expect(out.exitCode, 0, reason: name);
      final ext = name.lastIndexOf('.');
      expect(out.stdout, '$file|$name|${name.substring(0, ext)}', reason: name);
    }
    expect(dir.listSync().where((e) => e.path.contains('PWNED')), isEmpty);
  });

  test(r'shell variables like ${HOME} and ${PORT:-8080} are left to the shell', () {
    const t = TaskSpec(id: 'x', label: 'x', command: r'echo ${PORT:-8080} ${HOME} ${workspace}');
    expect(resolveTask('p', t, '/w s', null).command, r"echo ${PORT:-8080} ${HOME} '/w s'");
  });

  test('a file task without an open file is refused with a message', () {
    const t = TaskSpec(id: 'run', label: 'Run file', command: r'python3 ${file}', scope: 'file');
    expect(() => resolveTask('python', t, '/w', null), throwsArgumentError);
  });
}
