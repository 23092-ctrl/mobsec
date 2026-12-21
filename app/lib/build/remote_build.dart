/// Running one build (Batch 11): on the phone's Linux, or on an SSH host with an incremental,
/// checksum-verified upload, live logs, cancellation, a single build per workspace at a time, and
/// verified artifact download. Exposed as a [RunningProcess], so the existing terminal shows it
/// (and its Stop button cancels it). Exit code 0 means: the build finished with status 0 *and*
/// every expected artifact was found, transferred intact and has the right structure.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:path/path.dart' as p;

import '../run/runner.dart';
import 'build_target.dart';
import 'capability.dart';
import 'transfer_policy.dart';

/// Where artifacts land in the project (MOBSEC's own folder: never uploaded, overwritten per target).
const artifactsDir = 'build-outputs';

/// Runs [command] with the remote user's login environment (PATH with SDKs set up in their
/// profile: Flutter in ~/.zshrc, Homebrew on macOS), but executed by POSIX /bin/sh: the login
/// shell may be zsh or fish, which do not run POSIX scripts the same way.
///
/// Never given a terminal: an interactive startup script (an oh-my-zsh update check, a prompt in
/// ~/.bashrc) would otherwise wait for an answer forever. Seen on a real host: oh-my-zsh's
/// check_for_upgrade.sh blocked a build for 22 minutes. DISABLE_AUTO_UPDATE also asks oh-my-zsh
/// not to check.
String loginShell(String command, {bool replace = true}) =>
    '${replace ? 'exec ' : ''}env DISABLE_AUTO_UPDATE=true "\${SHELL:-/bin/sh}" -lic ${shq('exec /bin/sh -c ${shq(command)}')} 2>&1 </dev/null';

/// One command, its exit code and combined output (no pty).
Future<(int, String)> sshRun(SSHClient c, String command, {List<int>? stdin, Duration timeout = const Duration(minutes: 2)}) async {
  final s = await c.execute(command);
  final out = BytesBuilder();
  final a = s.stdout.listen(out.add);
  final b = s.stderr.listen(out.add);
  if (stdin != null) s.stdin.add(Uint8List.fromList(stdin));
  await s.stdin.close();
  await s.done.timeout(timeout, onTimeout: () => s.close());
  await a.cancel();
  await b.cancel();
  return (s.exitCode ?? -1, utf8.decode(out.takeBytes(), allowMalformed: true));
}

Future<HostCapabilities> probeSsh(SSHClient c, [List<ToolReq> tools = allTools]) async {
  final (code, out) = await sshRun(c, loginShell(probeScript(tools)), timeout: const Duration(minutes: 3));
  // No host lines means the check did not run (connection cut, shell error): that is a failed
  // check, not "nothing installed".
  if (!out.contains('H|os|')) {
    final shown = out.trim().replaceAll(RegExp(r'\s+'), ' ');
    throw StateError('no answer to the capability check (exit $code${shown.isEmpty ? '' : ': ${shown.length > 100 ? shown.substring(0, 100) : shown}'})');
  }
  return parseProbe(out);
}

/// Entries of a zip archive (central directory), without unpacking it.
Future<List<String>> zipNames(File f) async {
  final raf = await f.open();
  try {
    final len = await raf.length();
    final tail = min(len, 65557);
    await raf.setPosition(len - tail);
    final buf = await raf.read(tail);
    var eocd = -1;
    for (var i = buf.length - 22; i >= 0; i--) {
      if (buf[i] == 0x50 && buf[i + 1] == 0x4b && buf[i + 2] == 5 && buf[i + 3] == 6) {
        eocd = i;
        break;
      }
    }
    if (eocd < 0) return const [];
    final bd = ByteData.sublistView(buf);
    final count = bd.getUint16(eocd + 10, Endian.little);
    final cdSize = bd.getUint32(eocd + 12, Endian.little);
    final cdOff = bd.getUint32(eocd + 16, Endian.little);
    await raf.setPosition(cdOff);
    final cd = await raf.read(cdSize);
    final cv = ByteData.sublistView(cd);
    final names = <String>[];
    var o = 0;
    for (var n = 0; n < count && o + 46 <= cd.length; n++) {
      if (cv.getUint32(o, Endian.little) != 0x02014b50) break;
      final nl = cv.getUint16(o + 28, Endian.little), el = cv.getUint16(o + 30, Endian.little), cl = cv.getUint16(o + 32, Endian.little);
      names.add(utf8.decode(cd.sublist(o + 46, o + 46 + nl), allowMalformed: true));
      o += 46 + nl + el + cl;
    }
    return names;
  } finally {
    await raf.close();
  }
}

Future<String> sha256File(File f) async => (await sha256.bind(f.openRead()).first).toString();

class LocalFile {
  final String rel;
  final int size;
  final String sha;
  const LocalFile(this.rel, this.size, this.sha);
}

/// The project as it would be uploaded: files with hashes, and what was withheld and why.
class ProjectScan {
  final List<LocalFile> files;
  final Map<String, String> withheld;
  const ProjectScan(this.files, this.withheld);
  int get bytes => files.fold(0, (s, f) => s + f.size);
}

/// Walks the project (streaming hashes, never whole files in memory except small text checks).
Future<ProjectScan> scanProject(String root) async {
  final files = <LocalFile>[];
  final withheld = <String, String>{};
  Future<void> walk(Directory d) async {
    await for (final e in d.list(followLinks: false)) {
      final rel = p.relative(e.path, from: root).replaceAll('\\', '/');
      if (e is Link) {
        withheld[rel] = 'symbolic link';
        continue;
      }
      final why = rel.startsWith('$artifactsDir/') || rel == artifactsDir ? 'build outputs' : excludedByName(rel);
      if (why != null) {
        if (e is File || !const {'build', '.dart_tool', 'node_modules', '.git', '.gradle', artifactsDir}.contains(p.basename(rel))) withheld[rel] = why;
        continue;
      }
      if (!safeRelative(rel)) {
        withheld[rel] = 'unsafe file name';
        continue;
      }
      if (e is Directory) {
        await walk(e);
      } else if (e is File) {
        final size = await e.length();
        if (size <= 1024 * 1024) {
          final bytes = await e.readAsBytes();
          if (!bytes.contains(0)) {
            final secret = secretIn(utf8.decode(bytes, allowMalformed: true));
            if (secret != null) {
              withheld[rel] = 'looks like it contains a $secret';
              continue;
            }
          }
        }
        files.add(LocalFile(rel, size, await sha256File(e)));
      }
    }
  }

  await walk(Directory(root));
  files.sort((a, b) => a.rel.compareTo(b.rel));
  return ProjectScan(files, withheld);
}

const _hashFn = 'H(){ if command -v sha256sum >/dev/null 2>&1; then sha256sum "\$1"; else shasum -a 256 "\$1"; fi; }';

/// Remote SHA-256 of the given workspace-relative paths (missing files are absent from the map).
Future<Map<String, String>> remoteHashes(SSHClient c, String ws, List<String> rels) async {
  if (rels.isEmpty) return {};
  final (_, out) = await sshRun(c, 'cd $ws 2>/dev/null || exit 0; $_hashFn; while IFS= read -r f; do [ -f "\$f" ] && H "\$f"; done',
      stdin: utf8.encode('${rels.join('\n')}\n'), timeout: const Duration(minutes: 5));
  final m = <String, String>{};
  for (final line in const LineSplitter().convert(out)) {
    final i = line.indexOf(' ');
    if (i == 64) m[line.substring(i).trim().replaceFirst(RegExp(r'^\*'), '')] = line.substring(0, 64);
  }
  return m;
}

enum BuildPlace { local, ssh, cloud }

/// One build, as a process for the terminal.
class BuildRun implements RunningProcess {
  final BuildTarget target;
  final BuildPlace place;
  final String projectRoot;
  final String hostLabel;
  /// Opens an authenticated client (SSH builds).
  final Future<SSHClient> Function()? connect;
  /// Runs a local command in the phone's Linux and streams its output (local builds).
  final RunningProcess Function(String command, String cwd)? startLocal;
  final String projectKey;
  final Duration timeout;
  final String id = '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${Random().nextInt(1 << 20).toRadixString(36)}';

  final _out = StreamController<Uint8List>();
  final _exit = Completer<int>();
  bool _cancelled = false;
  SSHClient? _client;
  RunningProcess? _localProc;
  SSHSession? _remote;
  String? _ws;

  /// Timings (ms) and sizes, for the report.
  final metrics = <String, num>{};
  /// Verified artifacts (project-relative paths).
  final artifacts = <String>[];

  BuildRun({
    required this.target,
    required this.place,
    required this.projectRoot,
    required this.projectKey,
    this.hostLabel = '',
    this.connect,
    this.startLocal,
    this.timeout = const Duration(minutes: 45),
  }) {
    _run();
  }

  void _say(String text, {String color = '36'}) => _out.add(Uint8List.fromList(utf8.encode('\x1b[${color}m▶ $text\x1b[0m\r\n')));

  Future<T> _timed<T>(String key, Future<T> Function() f) async {
    final sw = Stopwatch()..start();
    try {
      return await f();
    } finally {
      metrics[key] = sw.elapsedMilliseconds;
    }
  }

  Future<void> _run() async {
    var code = 1;
    final timer = Timer(timeout, () {
      _say('Build timed out after ${timeout.inMinutes} min: cancelling.', color: '31');
      kill();
    });
    try {
      code = place == BuildPlace.ssh ? await _runSsh() : await _runLocal();
    } catch (e) {
      _say(_cancelled ? 'Build cancelled.' : 'Build failed: $e', color: '31');
      code = _cancelled ? 130 : 1;
    } finally {
      timer.cancel();
      try {
        _client?.close();
      } catch (_) {}
      if (!_exit.isCompleted) _exit.complete(code);
      await _out.close();
    }
  }

  Future<int> _runLocal() async {
    _say('Building ${target.label} on this phone (session $id)');
    final proc = startLocal!(target.command, projectRoot);
    _localProc = proc;
    final sw = Stopwatch()..start();
    await proc.output.forEach(_out.add);
    final status = await proc.exitCode;
    metrics['build_ms'] = sw.elapsedMilliseconds;
    if (_cancelled) throw StateError('cancelled');
    if (status != 0) {
      _say('Build failed (exit $status).', color: '31');
      return status;
    }
    for (final g in target.artifacts) {
      for (final rel in await _localGlob(g)) {
        final path = p.join(projectRoot, rel);
        final FileSystemEntity e = FileSystemEntity.isDirectorySync(path) ? Directory(path) : File(path);
        final problem = await _checkArtifact(e);
        if (problem != null) {
          _say('$rel: $problem', color: '31');
          return 2;
        }
        artifacts.add(rel);
      }
    }
    return _finish();
  }

  Future<List<String>> _localGlob(String glob) async {
    final parts = glob.split('/');
    var found = <String>[''];
    for (final part in parts) {
      final next = <String>[];
      final re = RegExp('^${RegExp.escape(part).replaceAll(r'\*', '[^/]*')}\$');
      for (final base in found) {
        final dir = Directory(p.join(projectRoot, base));
        if (!await dir.exists()) continue;
        await for (final e in dir.list(followLinks: false)) {
          final name = p.basename(e.path);
          if (re.hasMatch(name)) next.add(base.isEmpty ? name : '$base/$name');
        }
      }
      found = next;
    }
    return found;
  }

  Future<String?> _checkArtifact(FileSystemEntity e) async {
    if (e is Directory) return (await e.list(recursive: true).any((x) => x is File)) ? null : 'empty folder';
    if (e is! File) return 'not found';
    final size = await e.length();
    final raf = await e.open();
    final head = await raf.read(4);
    await raf.close();
    final names = (target.kind == 'apk' || target.kind == 'aab') && size > 0 ? await zipNames(e) : const <String>[];
    return artifactProblem(target.kind, size, head, names: names);
  }

  int _finish() {
    if (artifacts.isEmpty) {
      _say('The build finished but produced none of the expected outputs (${target.artifacts.join(', ')}).', color: '31');
      return 3;
    }
    _say('Build succeeded: ${artifacts.join(', ')}', color: '32');
    return 0;
  }

  Future<int> _runSsh() async {
    _say('Connecting to $hostLabel…');
    var c = await _timed('connect_ms', () => connect!());
    _client = c;
    final (_, home) = await sshRun(c, 'printf %s "\$HOME"');
    final ws = _ws = '${home.trim()}/.mobsec-builds/$projectKey';
    final wsq = shq(ws);
    // One build per workspace: a previous session still running is reported, never duplicated.
    final (_, running) = await sshRun(c, 'f=$wsq/.mobsec-build/current; [ -f "\$f" ] && read id pid < "\$f" && kill -0 "\$pid" 2>/dev/null && echo "\$id"');
    if (running.trim().isNotEmpty) {
      _say('A build (session ${running.trim()}) is still running in this workspace on $hostLabel. Wait for it or cancel it before starting another.', color: '33');
      return 4;
    }

    _say('Preparing the project transfer…');
    final scan = await _timed('scan_ms', () => scanProject(projectRoot));
    metrics['files'] = scan.files.length;
    metrics['bytes'] = scan.bytes;
    if (scan.withheld.isNotEmpty) {
      final shown = scan.withheld.entries.where((e) => !e.value.startsWith('generated')).take(8).map((e) => '${e.key} (${e.value})');
      if (shown.isNotEmpty) _say('Not uploaded: ${shown.join(', ')}${scan.withheld.length > 8 ? '…' : ''}', color: '33');
    }
    await sshRun(c, 'mkdir -p $wsq/.mobsec-build');
    var sftp = await c.sftp();
    // A dropped connection (Wi-Fi to mobile data, a NAT timeout) is retried: reconnect up to 3
    // times and repeat the interrupted step; downloads resume where their partial file stopped.
    Future<T> retrying<T>(String what, Future<T> Function() op) async {
      for (var attempt = 1;; attempt++) {
        try {
          return await op();
        } catch (e) {
          if (_cancelled || attempt > 3 || e is StateError) rethrow;
          _say('Connection lost during $what: reconnecting ($attempt/3)…', color: '33');
          metrics['reconnects'] = (metrics['reconnects'] ?? 0) + 1;
          await Future<void>.delayed(Duration(seconds: 2 * attempt));
          await sftp.close().catchError((_) {});
          try {
            c.close();
          } catch (_) {}
          c = await connect!();
          _client = c;
          sftp = await c.sftp();
        }
      }
    }

    try {
      // Incremental: only files whose remote hash differs are sent; files removed locally are
      // removed remotely (only those MOBSEC uploaded before, listed in .mobsec-build/files).
      final before = await _timed('hash_remote_ms', () => remoteHashes(c, wsq, scan.files.map((f) => f.rel).toList()));
      final send = scan.files.where((f) => before[f.rel] != f.sha).toList();
      final (_, prevList) = await sshRun(c, 'cat $wsq/.mobsec-build/files 2>/dev/null');
      final now = scan.files.map((f) => f.rel).toSet();
      final stale = const LineSplitter().convert(prevList).where((r) => r.isNotEmpty && !now.contains(r) && safeRelative(r)).toList();
      if (stale.isNotEmpty) await sshRun(c, 'cd $wsq && xargs -0 rm -f --', stdin: utf8.encode(stale.join('\u0000')));
      final sendBytes = send.fold<int>(0, (s, f) => s + f.size);
      _say('Uploading ${send.length} of ${scan.files.length} files (${(sendBytes / 1024).toStringAsFixed(0)} KB; ${scan.files.length - send.length} unchanged)…');
      final dirs = send.map((f) => p.posix.dirname(f.rel)).where((d) => d != '.').toSet().toList();
      if (dirs.isNotEmpty) await sshRun(c, 'cd $wsq && xargs -0 mkdir -p --', stdin: utf8.encode(dirs.join('\u0000')));
      final sw = Stopwatch()..start();
      var done = 0;
      for (final f in send) {
        if (_cancelled) throw StateError('cancelled');
        final part = '$ws/${f.rel}.mobsec-part';
        await retrying('upload of ${f.rel}', () async {
          final h = await sftp.open(part, mode: SftpFileOpenMode.create | SftpFileOpenMode.truncate | SftpFileOpenMode.write);
          await h.write(File(p.join(projectRoot, f.rel)).openRead().map(Uint8List.fromList)).done;
          await h.close();
          await sftp.rename(part, '$ws/${f.rel}').catchError((_) async {
            await sftp.remove('$ws/${f.rel}');
            await sftp.rename(part, '$ws/${f.rel}');
          });
        });
        done += f.size;
        if (send.length > 20 && send.indexOf(f) % 20 == 19) _say('  ${(done * 100 / max(1, sendBytes)).round()}%');
      }
      metrics['upload_ms'] = sw.elapsedMilliseconds;
      metrics['upload_bytes'] = sendBytes;
      // Integrity: every uploaded file is re-hashed on the host.
      final after = await remoteHashes(c, wsq, send.map((f) => f.rel).toList());
      final bad = send.where((f) => after[f.rel] != f.sha).map((f) => f.rel).toList();
      if (bad.isNotEmpty) throw StateError('upload verification failed for ${bad.take(5).join(', ')}');
      await sshRun(c, 'cat > $wsq/.mobsec-build/files', stdin: utf8.encode('${scan.files.map((f) => f.rel).join('\n')}\n'));
      _say('Upload verified (SHA-256).', color: '32');

      // Build, streaming into the terminal. The wrapper records the session and its exit code.
      _say('Building ${target.label} on $hostLabel (session $id)…');
      final wrapped = 'cd $wsq && echo "$id \$\$" > .mobsec-build/current && ${loginShell(target.command, replace: false)}; e=\$?; echo \$e > .mobsec-build/$id.exit; rm -f .mobsec-build/current; exit \$e';
      final bsw = Stopwatch()..start();
      // No pty (see [loginShell]); output streams as plain text.
      final session = _remote = await c.execute('sh -c ${shq(wrapped)}');
      final o1 = session.stdout.listen(_out.add);
      final o2 = session.stderr.listen(_out.add);
      await session.done.catchError((_) {});
      await o1.cancel();
      await o2.cancel();
      metrics['build_ms'] = bsw.elapsedMilliseconds;
      if (_cancelled) throw StateError('cancelled');
      final (_, ex) = await sshRun(c, 'cat $wsq/.mobsec-build/$id.exit 2>/dev/null');
      final status = int.tryParse(ex.trim()) ?? session.exitCode ?? -1;
      if (status != 0) {
        _say('Build failed on $hostLabel (exit $status).', color: '31');
        return status == 0 ? 1 : status;
      }

      // Artifacts: found by the target's globs, hashed remotely, downloaded, re-hashed, checked.
      _say('Downloading artifacts…');
      final dsw = Stopwatch()..start();
      final globs = target.artifacts.map((g) => g.split('/').map((s) => s.contains('*') ? s : shq(s)).join('/')).join(' ');
      final (_, list) = await sshRun(c, 'cd $wsq && $_hashFn; for g in $globs; do [ -e "\$g" ] || continue; '
          'if [ -d "\$g" ]; then find "\$g" -type f | while IFS= read -r f; do H "\$f"; done; else H "\$g"; fi; done');
      var bytes = 0;
      final seenRoots = <String>{};
      for (final line in const LineSplitter().convert(list)) {
        if (line.length < 67) continue;
        final sha = line.substring(0, 64);
        final rel = line.substring(64).trim().replaceFirst(RegExp(r'^\*'), '');
        if (!safeRelative(rel)) {
          _say('Skipped an artifact with an unsafe path: ${jsonEncode(rel)}', color: '33');
          continue;
        }
        final dest = File(p.join(projectRoot, artifactsDir, target.id, rel));
        if (!p.isWithin(p.join(projectRoot, artifactsDir), dest.path)) continue;
        await dest.parent.create(recursive: true);
        final part = File('${dest.path}.part');
        if (await part.exists()) await part.delete(); // a leftover from another session
        await retrying('download of $rel', () async {
          final have = await part.exists() ? await part.length() : 0;
          final rf = await sftp.open('$ws/$rel');
          final sink = part.openWrite(mode: FileMode.append);
          try {
            await sink.addStream(rf.read(offset: have));
          } finally {
            await sink.close();
            await rf.close().catchError((_) {}); // the channel may already be gone
          }
        });
        if (await sha256File(part) != sha) {
          await part.delete();
          throw StateError('download verification failed for $rel');
        }
        await part.rename(dest.path);
        bytes += await dest.length();
        seenRoots.add(p.relative(dest.path, from: projectRoot));
      }
      metrics['download_ms'] = dsw.elapsedMilliseconds;
      metrics['download_bytes'] = bytes;
      for (final g in target.artifacts) {
        for (final rel in await _localGlob('$artifactsDir/${target.id}/$g')) {
          final e = FileSystemEntity.typeSync(p.join(projectRoot, rel)) == FileSystemEntityType.directory ? Directory(p.join(projectRoot, rel)) : File(p.join(projectRoot, rel));
          final problem = await _checkArtifact(e);
          if (problem != null) {
            _say('$rel: $problem', color: '31');
            return 2;
          }
          artifacts.add(rel);
        }
      }
      if (artifacts.isNotEmpty) _say('Downloaded and verified ${(bytes / 1024).toStringAsFixed(0)} KB into $artifactsDir/${target.id}/', color: '32');
      return _finish();
    } finally {
      await sftp.close().catchError((_) {});
    }
  }

  @override
  Stream<Uint8List> get output => _out.stream;
  @override
  Future<int> get exitCode => _exit.future;
  @override
  void write(String data) => _remote?.stdin.add(Uint8List.fromList(utf8.encode(data)));
  @override
  void resize(int cols, int rows) => _remote?.resizeTerminal(cols, rows);
  @override
  /// Where the outputs are: an SSH build's artifacts are downloaded into the project, so once it
  /// succeeded the files are on the phone (the IDE's "install APK" then reads them locally).
  String get where => place == BuildPlace.local || (_exit.isCompleted && artifacts.isNotEmpty) ? 'linux' : hostLabel;

  /// Cancels: stops the local process, or kills the remote build's process group (pid recorded by
  /// the wrapper) over a fresh channel, then closes the session.
  @override
  void kill() {
    if (_cancelled) return;
    _cancelled = true;
    _localProc?.kill();
    final c = _client, ws = _ws;
    if (c != null && ws != null) {
      final f = shq('$ws/.mobsec-build/current');
      // The login shell may give commands their own process groups (zsh job control), so the
      // whole tree under the wrapper is stopped, children first.
      sshRun(c, 'k(){ for ch in \$(pgrep -P "\$1" 2>/dev/null); do k "\$ch"; done; kill -TERM "\$1" 2>/dev/null; }; '
              '[ -f $f ] && read id pid < $f && { k "\$pid"; kill -TERM -"\$pid" 2>/dev/null; rm -f $f; }')
          .whenComplete(() => _remote?.close())
          .catchError((_) => (-1, ''));
    }
  }
}
