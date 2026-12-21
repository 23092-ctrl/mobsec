// Real SSH builds against an actual host (Batch 11). Skipped unless MOBSEC_SSH_TEST is set:
//   MOBSEC_SSH_TEST=host:port:user:/path/to/private_key flutter test test/remote_build_ssh_test.dart
// The host needs the toolchains of the targets tested (here: cc + cmake, Flutter, a JDK and the
// Android SDK). Projects are created in a temporary folder; builds run in ~/.mobsec-builds/.
@Timeout(Duration(minutes: 40))
library;

import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobcode/build/build_target.dart';
import 'package:mobcode/build/remote_build.dart';
import 'package:path/path.dart' as p;

final cfg = Platform.environment['MOBSEC_SSH_TEST'];

Future<SSHClient> connect() async {
  final c = cfg!.split(':');
  final socket = await SSHSocket.connect(c[0], int.parse(c[1]), timeout: const Duration(seconds: 10));
  final client = SSHClient(socket, username: c[2], identities: SSHKeyPair.fromPem(File(c[3]).readAsStringSync()), onVerifyHostKey: (_, _) => true);
  await client.authenticated;
  return client;
}

Future<(int, String, BuildRun)> build(String root, BuildTarget t, {String key = 'test', void Function(BuildRun)? during}) async {
  final run = BuildRun(target: t, place: BuildPlace.ssh, projectRoot: root, projectKey: key, hostLabel: 'test-host', connect: connect);
  final log = StringBuffer();
  final sub = run.output.listen((b) => log.write(utf8.decode(b, allowMalformed: true)));
  during?.call(run);
  final code = await run.exitCode;
  await sub.cancel();
  return (code, log.toString(), run);
}

BuildTarget targetFor(String root, String id) => detectTargets(
    Directory(root).listSync().map((e) => p.basename(e.path)).toSet(), (n) => File(p.join(root, n)).readAsStringSync()).firstWhere((t) => t.id == id);

void main() {
  final skip = cfg == null ? 'MOBSEC_SSH_TEST not set (needs a real SSH build host)' : null;
  late Directory tmp;
  setUpAll(() => tmp = Directory.systemTemp.createTempSync('mobsec-b11-'));
  tearDownAll(() => tmp.deleteSync(recursive: true));

  test('capabilities of the real host are detected by execution', () async {
    final c = await connect();
    final h = await probeSsh(c);
    c.close();
    // ignore: avoid_print
    print('host: ${h.os} ${h.arch} ${h.libc} sdk=${h.androidSdk} tools=${h.tools.map((k, v) => MapEntry(k, v.state.name))}');
    expect(h.hostOs, HostOs.linux);
    expect(h.tool('cc').ok, isTrue);
  }, skip: skip);

  test('CMake project: upload, build, verified artifacts; incremental; secrets stay home', () async {
    final root = Directory(p.join(tmp.path, 'cdemo'))..createSync();
    File(p.join(root.path, 'CMakeLists.txt')).writeAsStringSync('cmake_minimum_required(VERSION 3.10)\nproject(demo C)\nadd_executable(demo main.c)\n');
    File(p.join(root.path, 'main.c')).writeAsStringSync('#include <stdio.h>\nint main(void){puts("hi");return 0;}\n');
    File(p.join(root.path, 'key.properties')).writeAsStringSync('storePassword=hunter2hunter2\n');
    File(p.join(root.path, 'notes.txt')).writeAsStringSync('-----BEGIN OPENSSH PRIVATE KEY-----\nxyz\n');
    final (code, log, run) = await build(root.path, targetFor(root.path, 'cmake'), key: 'cdemo');
    expect(code, 0, reason: log);
    expect(File(p.join(root.path, 'build-outputs/cmake/build/demo')).existsSync(), isTrue);
    expect(log, contains('Upload verified'));
    expect(log, contains('key.properties (may hold credentials)'));
    expect(log, contains('notes.txt (looks like it contains a private key)'));
    final c = await connect();
    final (_, ls) = await sshRun(c, 'ls -a ~/.mobsec-builds/cdemo');
    c.close();
    expect(ls, isNot(contains('key.properties')));
    expect(ls, isNot(contains('notes.txt')));
    // ignore: avoid_print
    print('cmake metrics: ${run.metrics}');
    // Second build: nothing changed, nothing uploaded.
    final (code2, log2, _) = await build(root.path, targetFor(root.path, 'cmake'), key: 'cdemo');
    expect(code2, 0);
    expect(log2, contains('Uploading 0 of 2 files'));
    // A local edit is sent alone; a removed file is removed remotely.
    File(p.join(root.path, 'main.c')).writeAsStringSync('#include <stdio.h>\nint main(void){puts("hi2");return 0;}\n');
    final (code3, log3, _) = await build(root.path, targetFor(root.path, 'cmake'), key: 'cdemo');
    expect(code3, 0);
    expect(log3, contains('Uploading 1 of 2 files'));
  }, skip: skip);

  // Needs the test server's PID file (MOBSEC_SSH_TEST_PIDFILE) to cut connections from the host side.
  test('a connection cut during the artifact download is resumed, and the result verified', () async {
    final pidFile = Platform.environment['MOBSEC_SSH_TEST_PIDFILE'];
    if (pidFile == null) return;
    final root = Directory(p.join(tmp.path, 'cbig'))..createSync();
    File(p.join(root.path, 'CMakeLists.txt')).writeAsStringSync('cmake_minimum_required(VERSION 3.10)\nproject(big C)\n'
        'execute_process(COMMAND head -c 40000000 /dev/urandom OUTPUT_FILE \${CMAKE_BINARY_DIR}/big.bin)\nadd_executable(big main.c)\n');
    File(p.join(root.path, 'main.c')).writeAsStringSync('int main(void){return 0;}\n');
    final run = BuildRun(target: targetFor(root.path, 'cmake'), place: BuildPlace.ssh, projectRoot: root.path, projectKey: 'cbig', hostLabel: 'test-host', connect: connect);
    final log = StringBuffer();
    run.output.listen((b) => log.write(utf8.decode(b, allowMalformed: true)));
    final part = File(p.join(root.path, 'build-outputs/cmake/build/big.bin.part'));
    var cut = false;
    for (var i = 0; i < 600 && !cut; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (part.existsSync() && part.lengthSync() > 5000000) {
        // Kill the per-connection server processes: the client sees the connection drop.
        // Each connection is an sshd-session process with a child that also holds the socket:
        // the whole tree under the listener is killed, as a lost connection would end it.
        final master = File(pidFile).readAsStringSync().trim();
        Future<List<String>> tree(String pid) async {
          final kids = (await Process.run('pgrep', ['-P', pid])).stdout.toString().trim().split('\n').where((x) => x.isNotEmpty).toList();
          return [for (final k in kids) ...[k, ...await tree(k)]];
        }
        final all = await tree(master);
        for (final k in all) {
          Process.killPid(int.parse(k), ProcessSignal.sigkill);
        }
        cut = all.isNotEmpty;
      }
    }
    expect(cut, isTrue, reason: 'the download was never caught in progress');
    final code = await run.exitCode;
    expect(code, 0, reason: log.toString());
    // ignore: avoid_print
    print("resume log: ${log.toString().replaceAll(RegExp(r"\x1b\[[0-9;]*m"), "")}");
    expect(log.toString(), contains("reconnecting (1/3)"));
    expect(File(p.join(root.path, 'build-outputs/cmake/build/big.bin')).lengthSync(), 40000000);
    // ignore: avoid_print
    print('resume metrics: ${run.metrics}');
  }, skip: skip);

  test('a failing build is reported as failed, not as success', () async {
    final root = Directory(p.join(tmp.path, 'cbad'))..createSync();
    File(p.join(root.path, 'CMakeLists.txt')).writeAsStringSync('cmake_minimum_required(VERSION 3.10)\nproject(bad C)\nadd_executable(bad main.c)\n');
    File(p.join(root.path, 'main.c')).writeAsStringSync('int main(void){ this is not C }\n');
    final (code, log, _) = await build(root.path, targetFor(root.path, 'cmake'), key: 'cbad');
    expect(code, isNot(0));
    expect(log, contains('Build failed'));
    expect(log, isNot(contains('Build succeeded')));
  }, skip: skip);

  test('cancellation stops the remote build; no second build while one runs', () async {
    final root = Directory(p.join(tmp.path, 'slow'))..createSync();
    File(p.join(root.path, 'CMakeLists.txt')).writeAsStringSync('cmake_minimum_required(VERSION 3.10)\nproject(slow C)\n'
        'execute_process(COMMAND sleep 300)\nadd_executable(slow main.c)\n');
    File(p.join(root.path, 'main.c')).writeAsStringSync('int main(void){return 0;}\n');
    final t = targetFor(root.path, 'cmake');
    final first = BuildRun(target: t, place: BuildPlace.ssh, projectRoot: root.path, projectKey: 'slow', hostLabel: 'test-host', connect: connect);
    final log = StringBuffer();
    first.output.listen((b) => log.write(utf8.decode(b, allowMalformed: true)));
    // Wait until the build is running remotely.
    for (var i = 0; i < 60 && !log.toString().contains('Building Native'); i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    await Future<void>.delayed(const Duration(seconds: 4));
    final (dupCode, dupLog, _) = await build(root.path, t, key: 'slow');
    expect(dupCode, 4, reason: dupLog);
    expect(dupLog, contains('still running'));
    first.kill();
    expect(await first.exitCode.timeout(const Duration(seconds: 30)), 130);
    await Future<void>.delayed(const Duration(seconds: 3));
    final c = await connect();
    final (_, ps) = await sshRun(c, 'ps -eo args= | grep -x "sleep 300" || echo none');
    c.close();
    expect(ps.trim(), 'none', reason: 'the remote build process must be gone');
  }, skip: skip);

  test('a Flutter project without platform folders (the IDE template) builds: the host generates them', () async {
    final root = Directory(p.join(tmp.path, 'ftpl'))..createSync();
    Directory(p.join(root.path, 'lib')).createSync();
    File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('name: ftpl\nenvironment:\n  sdk: ^3.5.0\ndependencies:\n  flutter:\n    sdk: flutter\nflutter:\n  uses-material-design: true\n');
    File(p.join(root.path, 'lib/main.dart')).writeAsStringSync("import 'package:flutter/material.dart';\nvoid main() => runApp(const MaterialApp(home: Text('hi')));\n");
    final (code, log, run) = await build(root.path, targetFor(root.path, 'flutter-apk'), key: 'ftpl');
    expect(code, 0, reason: log.length > 4000 ? log.substring(log.length - 4000) : log);
    expect(Directory(p.join(root.path, 'android')).existsSync(), isFalse, reason: 'the phone project is not changed');
    // ignore: avoid_print
    print('template apk metrics: ${run.metrics}');
  }, skip: skip);

  test('Flutter: web and debug APK built remotely; the APK is structurally checked', () async {
    final r = await Process.run('flutter', ['create', '--project-name', 'fdemo', '--platforms', 'android,web', p.join(tmp.path, 'fdemo')]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    final root = p.join(tmp.path, 'fdemo');
    for (final id in ['flutter-web', 'flutter-apk']) {
      final (code, log, run) = await build(root, targetFor(root, id), key: 'fdemo');
      expect(code, 0, reason: log.length > 4000 ? log.substring(log.length - 4000) : log);
      // ignore: avoid_print
      print('$id metrics: ${run.metrics} artifacts: ${run.artifacts}');
    }
    final apk = File(p.join(root, 'build-outputs/flutter-apk/build/app/outputs/flutter-apk/app-debug.apk'));
    expect(await zipNames(apk), contains('AndroidManifest.xml'));
  }, skip: skip);
}
