import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobcode/mobsec/labs.dart';
import 'package:mobcode/mobsec/progress.dart';
import 'package:mobcode/mobsec/receipt.dart';
import 'package:path/path.dart' as p;

/// Runs the independent verifier in its own process.
Future<ProcessResult> verify(String file) => Process.run('python3', ['../tools/verify_receipt.py', file]);

void main() {
  late Directory tmp;
  setUp(() async => tmp = await Directory.systemTemp.createTemp('mobsec_receipt'));
  tearDown(() => tmp.delete(recursive: true));

  test('a solved lab, exported and checked by tools/verify_receipt.py; one changed byte is caught', () async {
    // 1. Complete a real lab: unpack its archive, solve it as a student would, and check the
    //    flag with the app's own checker against the catalogue's hash.
    final cat = jsonDecode(File('assets/mobsec/labs.json').readAsStringSync()) as Map<String, dynamic>;
    final lab = Lab((cat['labs'] as List).cast<Map<String, dynamic>>().firstWhere((l) => l['id'] == 'linux-01'));
    final untar = await Process.run('tar', ['xzf', File('assets/mobsec/${lab.j['archive']}').absolute.path, '-C', tmp.path]);
    expect(untar.exitCode, 0, reason: '${untar.stderr}');
    final solve = await Process.run('sh', ['-c', "find . -name '.*' -type f -exec cat {} +"], workingDirectory: p.join(tmp.path, 'linux-01', 'files'));
    final flag = RegExp(r'MOBSEC\{[^}]*\}').firstMatch(solve.stdout as String)!.group(0)!;
    expect(LabManager.instance.checkFlag(lab, flag), isTrue);
    expect(LabManager.instance.checkFlag(lab, 'MOBSEC{wrong}'), isFalse);

    // 2. Progress as the app records it: one wrong flag, one hint, then solved (BKT updates).
    final linux = Bkt()..observe(false)..observe(true, weight: 0.75);
    final solvedAt = {'linux-01': DateTime.utc(2026, 12, 18, 21, 30).millisecondsSinceEpoch};
    final r = Receipt.build(
      device: '0123456789abcdef0123456789abcdef',
      solvedAt: solvedAt,
      skills: {'linux': (linux.pKnown, linux.observations), 'web': (0.1, 0)},
      hints: {'linux-01': 1},
      wrong: {'linux-01': 1},
    );
    expect(r.sha256Hex, sha256.convert(utf8.encode(r.canonical)).toString());

    // 3-4. Export, then the independent verifier says VALID.
    final file = File(p.join(tmp.path, 'receipt.json'))..writeAsStringSync(r.fileJson);
    final ok = await verify(file.path);
    expect(ok.exitCode, 0, reason: '${ok.stdout}${ok.stderr}');
    expect(ok.stdout, startsWith('VALID'));
    expect(ok.stdout, contains('linux-01'));

    // 5-6. Change one byte of the payload (a digit of the timestamp), keep the hash: INVALID.
    final bytes = file.readAsBytesSync();
    final at = utf8.decode(bytes).indexOf('"ts":') + 5;
    bytes[at] = bytes[at] == '9'.codeUnitAt(0) ? '8'.codeUnitAt(0) : bytes[at] + 1;
    final tampered = File(p.join(tmp.path, 'tampered.json'))..writeAsBytesSync(bytes);
    final bad = await verify(tampered.path);
    expect(bad.exitCode, 1, reason: '${bad.stdout}');
    expect(bad.stdout, startsWith('INVALID'));
  });

  test('malformed JSON and missing fields are rejected', () async {
    final broken = File(p.join(tmp.path, 'broken.json'))..writeAsStringSync('{"payload": {"version": 1,');
    final b = await verify(broken.path);
    expect(b.exitCode, 2);
    expect(b.stdout, startsWith('INVALID'));

    final r = Receipt.build(device: '0123456789abcdef0123456789abcdef', solvedAt: {'web-01': 1}, skills: {}, hints: {}, wrong: {});
    final j = jsonDecode(r.fileJson) as Map<String, dynamic>;
    (j['payload'] as Map).remove('hints');
    final missing = File(p.join(tmp.path, 'missing.json'))..writeAsStringSync(jsonEncode(j));
    final m = await verify(missing.path);
    expect(m.exitCode, 1);
    expect(m.stdout, contains('missing [\'hints\']'));

    // A pretty-printed but unchanged receipt is still valid: the hash covers the canonical form.
    final pretty = File(p.join(tmp.path, 'pretty.json'))..writeAsStringSync(const JsonEncoder.withIndent('  ').convert(jsonDecode(r.fileJson)));
    expect((await verify(pretty.path)).exitCode, 0);
  });

  test('canonical form: sorted keys, no spaces, integers only', () {
    final r = Receipt.build(device: '0123456789abcdef0123456789abcdef', solvedAt: {'b-2': 2, 'a-1': 1}, skills: {'web': (0.5, 1)}, hints: {}, wrong: {});
    expect(r.canonical,
        '{"device":"0123456789abcdef0123456789abcdef","hints":{},"skills":{"web":{"n":1,"pk":500}},"solved":[{"id":"a-1","ts":1},{"id":"b-2","ts":2}],"version":1,"wrong":{}}');
    expect(() => Receipt.build(device: 'not-hex', solvedAt: {}, skills: {}, hints: {}, wrong: {}), throwsArgumentError);
    expect(() => Receipt.build(device: '0123456789abcdef0123456789abcdef', solvedAt: {'Bad Id': 1}, skills: {}, hints: {}, wrong: {}), throwsArgumentError);
  });
}
