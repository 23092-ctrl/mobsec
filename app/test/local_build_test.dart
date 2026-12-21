// The local build path of BuildRun, run for real with the host's shell standing in for the
// phone's Linux (same code: command, streaming, exit status, artifact checks).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobcode/build/build_target.dart';
import 'package:mobcode/build/remote_build.dart';
import 'package:mobcode/run/runner.dart';

class HostProcess implements RunningProcess {
  final Process proc;
  final _out = StreamController<Uint8List>();
  HostProcess(this.proc) {
    var open = 2;
    void done() { if (--open == 0) _out.close(); }
    proc.stdout.listen((b) => _out.add(Uint8List.fromList(b)), onDone: done);
    proc.stderr.listen((b) => _out.add(Uint8List.fromList(b)), onDone: done);
  }
  @override Stream<Uint8List> get output => _out.stream;
  @override Future<int> get exitCode => proc.exitCode;
  @override void kill() => proc.kill();
  @override void write(String data) {}
  @override void resize(int cols, int rows) {}
  @override String get where => 'local';
}

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('mobsec-local-'));
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<(int, String)> build(BuildTarget t) async {
    final run = BuildRun(target: t, place: BuildPlace.local, projectRoot: tmp.path, projectKey: 'k',
        startLocal: (cmd, cwd) {
          final f = Process.start('sh', ['-c', cmd], workingDirectory: cwd);
          final c = StreamController<Uint8List>();
          final exit = Completer<int>();
          f.then((proc) {
            HostProcess(proc).output.listen(c.add, onDone: c.close);
            proc.exitCode.then(exit.complete);
          });
          return _Deferred(c.stream, exit.future);
        });
    final log = StringBuffer();
    run.output.listen((b) => log.write(utf8.decode(b, allowMalformed: true)));
    return (await run.exitCode, log.toString());
  }

  test('a folder artifact (go build -o bin/) is accepted: the Batch 11 emulator bug', () async {
    const t = BuildTarget(id: 'go', label: 'Go binary', project: 'Go', os: HostOs.any, tools: [], command: 'mkdir -p bin && printf x > bin/app', artifacts: ['bin'], kind: 'dir');
    final (code, log) = await build(t);
    expect(code, 0, reason: log);
    expect(log, contains('Build succeeded: bin'));
  });

  test('a file artifact with the wrong structure is rejected; a failing command fails; no output fails', () async {
    const apk = BuildTarget(id: 'a', label: 'APK', project: 'x', os: HostOs.any, tools: [], command: 'mkdir -p out && echo notazip > out/a.apk', artifacts: ['out/*.apk'], kind: 'apk');
    final (c1, l1) = await build(apk);
    expect(c1, 2, reason: l1);
    expect(l1, contains('not a zip archive'));
    const bad = BuildTarget(id: 'b', label: 'bad', project: 'x', os: HostOs.any, tools: [], command: 'exit 3', artifacts: ['out'], kind: 'dir');
    expect((await build(bad)).$1, 3);
    const none = BuildTarget(id: 'n', label: 'none', project: 'x', os: HostOs.any, tools: [], command: 'true', artifacts: ['nothing'], kind: 'dir');
    final (c3, l3) = await build(none);
    expect(c3, 3);
    expect(l3, contains('produced none of the expected outputs'));
  });
}

class _Deferred implements RunningProcess {
  @override final Stream<Uint8List> output;
  @override final Future<int> exitCode;
  _Deferred(this.output, this.exitCode);
  @override void kill() {}
  @override void write(String data) {}
  @override void resize(int cols, int rows) {}
  @override String get where => 'local';
}
