import 'dart:async';
import 'dart:io';

import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../l10n.dart';

enum LinuxEnvState { unsupported, notInstalled, installing, ready, failed }

/// A command ready to spawn: proot + its environment around the user command.
class WrappedCommand {
  final String executable;
  final List<String> arguments;
  final Map<String, String> environment;
  const WrappedCommand(this.executable, this.arguments, this.environment);
}

/// Embedded Linux (Alpine + proot), so python, node, git, compilers and
/// language servers run on the phone without root.
///
/// proot ships inside the APK as native libraries (the only executable
/// location an Android 10+ app owns); the Alpine rootfs is downloaded once,
/// verified against a pinned SHA-256, and extracted in the app's files dir.
class LinuxEnv extends ChangeNotifier {
  LinuxEnv._();
  static final instance = LinuxEnv._();

  static const alpineVersion = '3.24.2';
  /// Alpine's minirootfs per Android ABI, with the SHA-256 published by Alpine. x86_64 serves
  /// emulators and x86_64 devices; phones are arm64.
  static const _rootfs = {
    'arm64-v8a': ('aarch64', '9bf70a7f18ea44094cbb5f70c58f9af129c8214745743db0e68e5502cc2ce773'),
    'x86_64': ('x86_64', 'c5ca053cfe1d85c5b96dff8b9bc57045f7f184a30ffb6b65776409ca90388677'),
  };
  String _arch = 'aarch64';
  String _rootfsSha256 = '';
  String get _rootfsUrl =>
      'https://dl-cdn.alpinelinux.org/alpine/v3.24/releases/$_arch/alpine-minirootfs-$alpineVersion-$_arch.tar.gz';

  static const _channel = MethodChannel('mobcode/platform');

  /// Bumped when [_configure] changes, so existing installs get the new
  /// configuration on next start without reinstalling Linux.
  static const configVersion = 4;

  LinuxEnvState state = LinuxEnvState.notInstalled;
  String? error;

  /// 0..1 during download, null when indeterminate.
  double? progress;
  String step = '';

  late String _nativeLibDir;
  late String _base; // <files>/linux
  late String _projectsRoot; // bound into the rootfs at the same path

  String get rootfs => p.join(_base, 'alpine');
  String get _tmp => p.join(_base, 'tmp');
  String get _marker => p.join(rootfs, '.mobcode-ready');
  bool get isReady => state == LinuxEnvState.ready;

  /// Whether this build carries Alpine and the lab tools for this processor (phones): setup
  /// then needs no network.
  bool bundled = false;

  Future<void> init({required String projectsRoot}) async {
    _projectsRoot = projectsRoot;
    if (!Platform.isAndroid) {
      state = LinuxEnvState.unsupported;
      error = tr('Available on Android only', 'Disponible sur Android uniquement');
      return;
    }
    try {
      final env = (await _channel.invokeMapMethod<String, Object?>('environment'))!;
      _nativeLibDir = env['nativeLibraryDir'] as String;
      final abi = env['abi'] as String;
      final rootfs = _rootfs[abi];
      if (rootfs == null) {
        state = LinuxEnvState.unsupported;
        error = tr('Architecture $abi not supported (arm64 or x86_64 required)', 'Architecture $abi non prise en charge (arm64 ou x86_64 requis)');
        return;
      }
      _arch = rootfs.$1;
      _rootfsSha256 = rootfs.$2;
      if (!File(p.join(_nativeLibDir, 'libproot.so')).existsSync()) {
        state = LinuxEnvState.unsupported;
        error = tr('proot runtime missing from this app build', 'Runtime proot absent de cette version de l\'app');
        return;
      }
      _base = p.join((await getApplicationSupportDirectory()).path, 'linux');
      bundled = await _asset('assets/linux/$_arch/manifest.json') != null;
      state = File(_marker).existsSync() ? LinuxEnvState.ready : LinuxEnvState.notInstalled;
      // A shell of 0 bytes means the files were lost (power cut during setup): offer the
      // install again instead of failing every command with an obscure proot error.
      if (state == LinuxEnvState.ready && !_shellIntact()) {
        state = LinuxEnvState.notInstalled;
        error = tr('Linux files were damaged (for example by a power cut during setup). Install Linux again.',
            'Les fichiers de Linux sont endommagés (par exemple après une coupure pendant l\'installation). Réinstalle Linux.');
      }
      if (state == LinuxEnvState.ready && _installedConfigVersion() < configVersion) await _configure();
      // Linux installed by an older build: add the bundled lab tools once, in the background.
      if (state == LinuxEnvState.ready && !File(p.join(this.rootfs, _toolsMarker)).existsSync()) unawaited(installBundledTools());
    } catch (e) {
      state = LinuxEnvState.unsupported;
      error = '$e';
    }
    notifyListeners();
  }

  bool _shellIntact() {
    try {
      return File(p.join(rootfs, 'bin', 'busybox')).lengthSync() > 0;
    } catch (_) {
      return false;
    }
  }

  void _set(LinuxEnvState s, {String? stepText, double? prog, String? err}) {
    state = s;
    if (stepText != null) step = stepText;
    progress = prog;
    error = err;
    notifyListeners();
  }

  /// Downloads, verifies and extracts Alpine, then configures DNS and the
  /// shell profile. Safe to call again after a failure.
  Future<void> install() async {
    if (state == LinuxEnvState.installing || state == LinuxEnvState.unsupported) return;
    final archive = File(p.join(_base, 'rootfs.tar.gz'));
    try {
      await Directory(_tmp).create(recursive: true);
      // The APK carries Alpine for phones (assets/linux/aarch64, tools/fetch_offline_linux.py):
      // setup needs no network. Other builds download it.
      final bundled = await _asset('assets/linux/$_arch/rootfs.tar.gz');
      if (bundled != null) {
        _set(LinuxEnvState.installing, stepText: tr('Unpacking Alpine Linux $alpineVersion…', 'Décompression d\'Alpine Linux $alpineVersion…'), prog: null);
        await archive.writeAsBytes(bundled, flush: true);
      } else {
        _set(LinuxEnvState.installing, stepText: tr('Downloading Alpine Linux $alpineVersion…', 'Téléchargement d\'Alpine Linux $alpineVersion…'), prog: 0);
        await _download(Uri.parse(_rootfsUrl), archive);
      }

      _set(LinuxEnvState.installing, stepText: tr('Checking integrity…', 'Vérification de l\'intégrité…'));
      final digest = await sha256.bind(archive.openRead()).first;
      if (digest.toString() != _rootfsSha256) {
        throw StateError(tr('Archive corrupt or tampered with (unexpected SHA-256) — try again', 'Archive corrompue ou altérée (SHA-256 inattendu) — réessayez'));
      }

      _set(LinuxEnvState.installing, stepText: tr('Extracting…', 'Extraction…'));
      final dir = Directory(rootfs);
      if (await dir.exists()) await dir.delete(recursive: true);
      await dir.create(recursive: true);
      final tar = await Process.run('/system/bin/tar', ['-xzf', archive.path, '-C', rootfs]);
      if (tar.exitCode != 0) throw StateError(tr('Extraction failed: ${tar.stderr}', 'Extraction échouée : ${tar.stderr}'));

      _set(LinuxEnvState.installing, stepText: tr('Configuring…', 'Configuration…'));
      await _configure();

      _set(LinuxEnvState.installing, stepText: tr('Checking the environment…', 'Vérification de l\'environnement…'));
      final probe = await run('cat /etc/alpine-release && apk --version');
      if (probe.exitCode != 0) {
        throw StateError(tr('Linux failed to start: ${probe.stderr}${probe.stdout}', 'Le lancement de Linux a échoué : ${probe.stderr}${probe.stdout}').trim());
      }
      // Flush the extracted files to storage before declaring Linux ready: after a power cut,
      // unflushed files come back empty while the marker would say "ready" (seen on the
      // emulator: 84 of 141 files empty, every command failing).
      await Process.run('/system/bin/sync', const []);
      await File(_marker).writeAsString(alpineVersion, flush: true);
      _set(LinuxEnvState.installing, stepText: tr('Installing the lab tools (offline)…', 'Installation des outils des labs (hors ligne)…'));
      await installBundledTools();
      _set(LinuxEnvState.ready, stepText: tr('Alpine ${(probe.stdout as String).split('\n').first.trim()} ready', 'Alpine ${(probe.stdout as String).split('\n').first.trim()} prêt'));
    } catch (e) {
      _set(LinuxEnvState.failed, err: '$e');
    } finally {
      if (await archive.exists()) await archive.delete();
    }
  }

  static const _toolsMarker = 'etc/mobcode/offline-tools';

  Future<Uint8List?> _asset(String key) async {
    try {
      return (await rootBundle.load(key)).buffer.asUint8List();
    } catch (_) {
      return null; // not bundled for this architecture
    }
  }

  /// Installs the lab tools shipped in the APK (python3, jq, curl, binutils, unzip, file, xxd,
  /// netcat, tcpdump and their libraries) with `apk add --no-network`: Alpine's own signed
  /// packages, checked against the manifest's SHA-256 and by apk's signature check. Without a
  /// bundle, or if it fails, the toolbox still installs tools online; Linux stays usable.
  Future<bool> installBundledTools() async {
    final manifestBytes = await _asset('assets/linux/$_arch/manifest.json');
    if (manifestBytes == null) return false;
    final dir = Directory(p.join(rootfs, 'tmp', 'offline-tools'));
    try {
      final manifest = jsonDecode(utf8.decode(manifestBytes)) as Map<String, dynamic>;
      await dir.create(recursive: true);
      final files = <String>[];
      for (final pkg in (manifest['packages'] as List).cast<Map<String, dynamic>>()) {
        final data = await _asset('assets/linux/$_arch/packages/${pkg['file']}');
        if (data == null || sha256.convert(data).toString() != pkg['sha256']) throw StateError('bundled package ${pkg['file']} is damaged');
        await File(p.join(dir.path, pkg['file'] as String)).writeAsBytes(data, flush: true);
        files.add('/tmp/offline-tools/${pkg['file']}');
      }
      final r = await run('apk add --no-network --quiet ${files.join(' ')}');
      // apk's exit code also counts problems already in the package database (seen on an older
      // install: two packages flagged for reinstall made even an empty `apk add` exit 2), so
      // success is "every requested package is installed".
      final requested = (manifest['requested'] as List).cast<String>();
      final check = await run('apk info -e ${requested.join(' ')}');
      final present = (check.stdout as String).split('\n').where((l) => l.trim().isNotEmpty).length;
      if (present != requested.length) throw StateError('apk: ${r.stderr}${r.stdout}');
      await File(p.join(rootfs, _toolsMarker)).writeAsString((manifest['requested'] as List).join(' '), flush: true);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('offline tools: $e');
      return false;
    } finally {
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  }

  Future<void> _download(Uri url, File dest) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.getUrl(url);
      final res = await req.close();
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}', uri: url);
      final total = res.contentLength;
      var received = 0;
      final sink = dest.openWrite();
      await for (final chunk in res) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          progress = received / total;
          notifyListeners();
        }
      }
      await sink.close();
    } on SocketException catch (e) {
      throw StateError(tr('No Internet connection (${e.message})', 'Pas de connexion Internet (${e.message})'));
    } finally {
      client.close();
    }
  }

  int _installedConfigVersion() {
    try {
      return int.parse(File(p.join(rootfs, 'etc/mobcode/version')).readAsStringSync().trim());
    } catch (_) {
      return 0;
    }
  }

  Future<void> _configure() async {
    await Directory(p.join(rootfs, 'etc/mobcode')).create(recursive: true);
    // Android forbids netlink sockets to apps, so Node's os.networkInterfaces()
    // throws (uv_interface_addresses, EACCES). Vite, webpack-dev-server, Next…
    // call it to print LAN URLs and crash on start: degrade to loopback.
    await File(p.join(rootfs, 'etc/mobcode/node-android.cjs')).writeAsString(r'''
'use strict';
const os = require('os');
const original = os.networkInterfaces;
os.networkInterfaces = function networkInterfaces() {
  try {
    return original.call(os);
  } catch (_) {
    return {
      lo: [{ address: '127.0.0.1', netmask: '255.0.0.0', family: 'IPv4', mac: '00:00:00:00:00:00', internal: true, cidr: '127.0.0.1/8' }],
    };
  }
};
// /proc/stat is off-limits to Android apps, so os.cpus() is empty. Tools
// size worker pools with os.cpus().length (0 workers = npm and bundlers can
// stall): report the real parallelism (sched_getaffinity) instead.
const originalCpus = os.cpus;
os.cpus = function cpus() {
  const list = originalCpus.call(os);
  if (list && list.length) return list;
  const n = typeof os.availableParallelism === 'function' ? os.availableParallelism() : 4;
  return Array.from({ length: Math.max(1, n) }, () => ({
    model: 'cpu', speed: 0, times: { user: 0, nice: 0, sys: 0, idle: 0, irq: 0 },
  }));
};
''');
    // npm defaults tuned for a phone: no audit/fund/update round-trips.
    await File(p.join(rootfs, 'etc/npmrc')).writeAsString(
      'update-notifier=false\nfund=false\naudit=false\nprogress=false\n'
      'fetch-retries=4\nfetch-timeout=120000\nmaxsockets=8\n',
    );
    // musl reads /etc/resolv.conf, which Android does not provide.
    await File(p.join(rootfs, 'etc/resolv.conf')).writeAsString('nameserver 1.1.1.1\nnameserver 8.8.8.8\n');
    await File(p.join(rootfs, 'etc/hosts')).writeAsString('127.0.0.1 localhost\n::1 localhost\n');
    await File(p.join(rootfs, 'etc/profile.d/mobcode.sh')).writeAsString(r'''
export PS1='\[\e[32m\]\w\[\e[0m\] $ '
export LANG=C.UTF-8
export PIP_BREAK_SYSTEM_PACKAGES=1
export PATH="$HOME/.local/bin:$HOME/.npm-global/bin:$HOME/go/bin:$HOME/.cargo/bin:$PATH"
export NPM_CONFIG_PREFIX="$HOME/.npm-global"
export NODE_OPTIONS="--require /etc/mobcode/node-android.cjs --dns-result-order=ipv4first ${NODE_OPTIONS:-}"
export npm_config_globalconfig=/etc/npmrc
export PIP_DISABLE_PIP_VERSION_CHECK=1
''');
    // clangd parses C++ like Run compiles it (C++20), otherwise modern code
    // compiles fine but shows bogus errors in the editor.
    await Directory(p.join(rootfs, 'root/.config/clangd')).create(recursive: true);
    await File(p.join(rootfs, 'root/.config/clangd/config.yaml')).writeAsString(r'''
If:
  PathMatch: .*\.(cpp|cc|cxx|c\+\+|hpp|hh|hxx|ipp|tpp)
CompileFlags:
  Add: [-std=c++20]
''');
    await File(p.join(rootfs, 'etc/mobcode/version')).writeAsString('$configVersion');
    await Directory(p.join(rootfs, 'root')).create(recursive: true);
  }

  /// proot invocation running [command] with `sh -lc` in [cwd].
  /// [killOnExit] (the default) ends every process the command started when it returns;
  /// [spawn] turns it off so a lab's background service outlives its start script.
  WrappedCommand wrap(String? command, {required String cwd, Map<String, String> env = const {}, bool killOnExit = true}) {
    // A directory inside the rootfs has a different path inside Linux
    // (<rootfs>/root/labs/x → /root/labs/x).
    if (p.isWithin(rootfs, cwd)) cwd = '/${p.relative(cwd, from: rootfs)}';
    final args = <String>[
      if (killOnExit) '--kill-on-exit',
      '--link2symlink',
      '-0',
      '-r', rootfs,
      '-b', '/dev',
      '-b', '/proc',
      '-b', '/sys',
      '-b', '/dev/urandom:/dev/random',
      // Projects keep the same absolute path inside Linux, so paths shown by
      // the editor, compilers and LSP diagnostics all match.
      '-b', _projectsRoot,
      '-w', cwd,
      '/bin/sh',
      '-l',
      if (command != null) ...['-c', command],
    ];
    return WrappedCommand(p.join(_nativeLibDir, 'libproot.so'), args, {
      'LD_LIBRARY_PATH': _nativeLibDir,
      'PROOT_LOADER': p.join(_nativeLibDir, 'libproot-loader.so'),
      'PROOT_TMP_DIR': _tmp,
      'HOME': '/root',
      'USER': 'root',
      'TERM': 'xterm-256color',
      'LANG': 'C.UTF-8',
      'PATH': '/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin',
      'TMPDIR': '/tmp',
      ...env,
    });
  }

  /// Runs a command to completion inside Linux (probes, apk queries, git).
  Future<ProcessResult> run(String command, {String? cwd}) {
    final w = wrap(command, cwd: cwd ?? '/root');
    return Process.run(w.executable, w.arguments, environment: w.environment, includeParentEnvironment: false);
  }

  /// Starts [command] inside Linux without waiting, for services that must keep running after
  /// the command returns (a lab's start.sh backgrounds its server). Without --kill-on-exit, this
  /// proot lives as long as the processes it started; stop them with [run] (`kill <pid>`).
  Future<void> spawn(String command, {String? cwd}) async {
    final w = wrap(command, cwd: cwd ?? '/root', killOnExit: false);
    await Process.start(w.executable, w.arguments,
        environment: w.environment, includeParentEnvironment: false, mode: ProcessStartMode.detached);
  }

  /// Names of all installed Alpine packages (one call for the whole store).
  /// Shell test for one package spec: `cmd:x` (an apk "provides", used for
  /// version-named packages like clang22-extra-tools) is satisfied when the
  /// command exists; a plain name when apk reports it installed.
  static String _isInstalled(String pkg) =>
      pkg.startsWith('cmd:') ? 'command -v ${pkg.substring(4)} >/dev/null 2>&1' : 'apk info -e $pkg >/dev/null 2>&1';

  /// Installed Alpine packages, plus the `cmd:x` specs among [provides] whose
  /// command exists (one call for the whole store).
  Future<Set<String>> installedPackages({Iterable<String> provides = const []}) async {
    if (!isReady) return const {};
    final cmds = provides.where((p) => p.startsWith('cmd:')).toSet();
    final script = StringBuffer('apk info 2>/dev/null; ');
    for (final c in cmds) {
      script.write('${_isInstalled(c)} && echo $c; ');
    }
    final r = await run(script.toString());
    return {
      for (final l in (r.stdout as String).split('\n'))
        if (l.trim().isNotEmpty) l.trim(),
    };
  }

  /// Which of [packages] are not installed yet (apk names or `cmd:x`).
  Future<List<String>> missingPackages(List<String> packages) async {
    if (packages.isEmpty || !isReady) return const [];
    final script = packages.map((p) => '${_isInstalled(p)} || echo $p').join('; ');
    final r = await run(script);
    return [
      for (final line in (r.stdout as String).split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
    ];
  }

  /// Removes the environment (all installed packages and files in /root).
  Future<void> uninstall() async {
    final dir = Directory(_base);
    // Linux files may be read-only (proot -0 keeps modes): make them writable.
    if (await dir.exists()) {
      await Process.run('/system/bin/chmod', ['-R', 'u+rwx', dir.path]);
      await dir.delete(recursive: true);
    }
    _set(LinuxEnvState.notInstalled, stepText: '');
  }

  Future<int> diskUsageBytes() async {
    final r = await Process.run('/system/bin/du', ['-sk', _base]);
    return (int.tryParse((r.stdout as String).split(RegExp(r'\s')).first) ?? 0) * 1024;
  }
}
