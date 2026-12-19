import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobcode/workspace/git_env.dart';

/// The commit path of the Source control panel and of the git plugin, with real git: the
/// project's .mobcode/env (tokens) must not reach the commit or the remote.
void main() {
  late Directory dir;
  Future<ProcessResult> sh(String cmd, {String? cwd}) => Process.run('sh', ['-c', cmd],
      workingDirectory: cwd ?? '${dir.path}/proj',
      environment: {'GIT_AUTHOR_NAME': 't', 'GIT_AUTHOR_EMAIL': 't@t', 'GIT_COMMITTER_NAME': 't', 'GIT_COMMITTER_EMAIL': 't@t'});

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('git_env');
    await sh('git init -q --bare remote.git && mkdir -p proj/.mobcode && cd proj && git init -q && '
        "printf '.env\\n' > .gitignore && echo 'print(1)' > main.py && echo 'GITHUB_TOKEN=ghp_FAKE' > .mobcode/env && "
        'git remote add origin ../remote.git', cwd: dir.path);
  });
  tearDown(() => dir.delete(recursive: true));

  test('before: git add -A commits .mobcode/env (the leak)', () async {
    await sh('git add -A && git commit -q -m x');
    expect((await sh('git ls-tree -r --name-only HEAD')).stdout, contains('.mobcode/env'));
  });

  test('commit + push with the prefix: the env file stays out', () async {
    final r = await sh('${excludeProjectEnv}git add -A && git commit -q -m "mobcode: update" && git push -q origin HEAD:main');
    expect(r.exitCode, 0, reason: '${r.stderr}');
    final pushed = (await sh('git --git-dir=../remote.git ls-tree -r --name-only main')).stdout as String;
    expect(pushed, contains('main.py'));
    expect(pushed, isNot(contains('.mobcode/env')));
    // The file is still there for the tasks, and the exclude line is written once.
    expect(File('${dir.path}/proj/.mobcode/env').existsSync(), isTrue);
    await sh('${excludeProjectEnv}true');
    final exclude = File('${dir.path}/proj/.git/info/exclude').readAsLinesSync();
    expect(exclude.where((l) => l == '.mobcode/env').length, 1);
  });

  test('outside a repository the prefix does nothing and does not fail', () async {
    final r = await sh('${excludeProjectEnv}echo ok', cwd: dir.path);
    expect(r.stdout, 'ok\n');
    expect(Directory('${dir.path}/.git').existsSync(), isFalse);
  });
}
