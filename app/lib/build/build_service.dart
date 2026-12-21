/// The adaptive build service (Batch 11): probes where a target can be built (cached), plans,
/// keeps the user's build settings and per-host upload trust, and starts [BuildRun]s.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_services.dart';
import '../linuxenv/linux_env.dart';
import '../run/runner.dart';
import '../run/ssh_profiles.dart';
import '../workspace/projects.dart';
import 'build_target.dart';
import 'capability.dart';
import 'planner.dart';
import 'remote_build.dart';

/// A cloud build service MOBSEC can submit builds to. None ships configured: a provider is added
/// only once its account, supported targets and cost model are known (see the Batch 11 report).
abstract class CloudBuildProvider {
  String get id;
  String get label;
  Future<bool> get configured;
  Future<bool> get authenticated;
  Set<String> get supportedTargets;
  bool get metered;
  Future<bool> get withinQuota;
  /// Submits a build and returns it as a process (logs, cancellation, artifacts).
  Future<RunningProcess> submit(BuildTarget target, String projectRoot);
}

/// Network state from Android (ConnectivityManager): connected and validated (internet works).
class NetState {
  final bool connected, validated, wifi, cellular;
  const NetState({this.connected = true, this.validated = true, this.wifi = false, this.cellular = false});
}

class BuildService {
  BuildService._();
  static final instance = BuildService._();
  static const _channel = MethodChannel('mobcode/platform');
  static const capsTtl = Duration(minutes: 10);

  /// Registered cloud providers (empty: none is configured in this build).
  final clouds = <CloudBuildProvider>[];
  final _caps = <String, HostCapabilities>{};

  // ---- settings --------------------------------------------------------------------------
  Future<BuildPrefs> prefs() async {
    final sp = await SharedPreferences.getInstance();
    return BuildPrefs(
      autoRemoteFallback: sp.getBool('build_auto_fallback') ?? true,
      preferRemote: sp.getBool('build_prefer_remote') ?? false,
      preferredHost: sp.getString('build_preferred_host'),
    );
  }

  Future<void> setPref(String key, Object? value) async {
    final sp = await SharedPreferences.getInstance();
    if (value == null) {
      await sp.remove(key);
    } else if (value is bool) {
      await sp.setBool(key, value);
    } else {
      await sp.setString(key, '$value');
    }
  }

  Future<Trust> trust(String hostId) async => (await SharedPreferences.getInstance()).getString('build_trust_$hostId') == 'trusted' ? Trust.trusted : Trust.ask;
  Future<void> setTrust(String hostId, Trust t) async {
    final sp = await SharedPreferences.getInstance();
    t == Trust.trusted ? await sp.setString('build_trust_$hostId', 'trusted') : await sp.remove('build_trust_$hostId');
  }

  // ---- network ---------------------------------------------------------------------------
  Future<NetState> network() async {
    try {
      final m = await _channel.invokeMapMethod<String, Object?>('network');
      if (m == null) return const NetState();
      return NetState(connected: m['connected'] == true, validated: m['validated'] == true, wifi: m['wifi'] == true, cellular: m['cellular'] == true);
    } catch (_) {
      return const NetState(); // not on Android: assume a working network
    }
  }

  Future<void> openNetworkSettings() async {
    try {
      await _channel.invokeMethod('openNetworkSettings');
    } catch (_) {}
  }

  // ---- capabilities ----------------------------------------------------------------------
  void invalidate([String? key]) => key == null ? _caps.clear() : _caps.remove(key);

  HostCapabilities? _fresh(String key) {
    final c = _caps[key];
    return c != null && DateTime.now().difference(c.at) < capsTtl ? c : null;
  }

  /// The phone's own Linux, probed by running each tool there (null when Linux is not set up).
  /// Only [tools] are run (the selected target's), and the check is bounded: a phone that does not
  /// answer in 60 s is reported as such, never waited on silently.
  Future<HostCapabilities?> localCaps([List<ToolReq> tools = allTools]) async {
    final env = LinuxEnv.instance;
    if (!env.isReady) return null;
    final key = 'phone:${tools.map((t) => t.id).join(',')}';
    final cached = _fresh(key);
    if (cached != null) return cached;
    final r = await env.run(probeScript(tools)).timeout(const Duration(seconds: 60));
    if (!'${r.stdout}'.contains('H|os|')) throw TimeoutException('no answer from the phone\'s Linux (exit ${r.exitCode}: ${'${r.stderr}'.trim()})');
    return _caps[key] = parseProbe('${r.stdout}');
  }

  /// Every SSH profile: reachability, then (if reachable) its probed capabilities.
  Future<List<HostCandidate>> hosts([List<ToolReq> tools = allTools]) async {
    final store = AppServices.instance.ssh;
    final out = <HostCandidate>[];
    NetState? net;
    for (final prof in await store.list()) {
      final t = await trust(prof.id);
      final key = 'ssh:${prof.id}:${tools.map((t) => t.id).join(',')}';
      final cached = _fresh(key);
      if (cached != null) {
        out.add(HostCandidate(id: prof.id, label: prof.label, reach: Reach.ok, caps: cached, trust: t));
        continue;
      }
      SSHClient? c;
      final sw = Stopwatch()..start();
      var connected = false;
      try {
        c = await store.connect(prof).timeout(const Duration(seconds: 20));
        connected = true;
        lastTimings['ssh_connect_ms:${prof.label}'] = sw.elapsedMilliseconds;
        final caps = _caps[key] = await probeSsh(c, tools);
        lastTimings['ssh_probe_ms:${prof.label}'] = sw.elapsedMilliseconds - lastTimings['ssh_connect_ms:${prof.label}']!;
        out.add(HostCandidate(id: prof.id, label: prof.label, reach: Reach.ok, caps: caps, trust: t));
      } on HostKeyMismatch {
        out.add(HostCandidate(id: prof.id, label: prof.label, reach: Reach.hostKeyChanged, trust: t));
      } on SSHAuthError {
        out.add(HostCandidate(id: prof.id, label: prof.label, reach: Reach.authFailed, trust: t));
      } catch (e) {
        if (connected) {
          debugPrint('build-plan: probing ${prof.label} failed: $e');
          final msg = '$e';
          out.add(HostCandidate(id: prof.id, label: prof.label, reach: Reach.probeFailed, trust: t, error: msg.length > 120 ? msg.substring(0, 120) : msg));
          continue;
        }
        // A host on the local network can work without internet: Android's state only explains
        // a failure, it never prevents the attempt.
        net ??= await network();
        out.add(HostCandidate(id: prof.id, label: prof.label,
            reach: !net.connected ? Reach.noNetwork : (!net.validated ? Reach.noInternet : Reach.unreachable), trust: t));
      } finally {
        c?.close();
      }
    }
    return out;
  }

  Future<List<CloudCandidate>> cloudCandidates() async => [
        for (final c in clouds)
          CloudCandidate(id: c.id, label: c.label, configured: await c.configured, authenticated: await c.authenticated,
              targets: c.supportedTargets, metered: c.metered, withinQuota: await c.withinQuota),
      ];

  /// Durations (ms) of the last plan's checks, for diagnostics and the Batch 11 measurements.
  final lastTimings = <String, int>{};

  Future<BuildPlan> planFor(BuildTarget t) async {
    final sw = Stopwatch()..start();
    lastTimings.clear();
    var localNote = '';
    // The phone and the hosts are checked in parallel.
    final results = await Future.wait([
      () async {
        final s = Stopwatch()..start();
        try {
          final r = await localCaps(t.tools);
          lastTimings['local_probe_ms'] = s.elapsedMilliseconds;
          return r;
        } on TimeoutException catch (e) {
          lastTimings['local_probe_ms'] = s.elapsedMilliseconds;
          localNote = e.message ?? 'the phone\'s check timed out (60 s)';
          return null;
        }
      }(),
      hosts(t.tools),
    ]);
    final p = plan(t, local: results[0] as HostCapabilities?, localNote: localNote, hosts: results[1] as List<HostCandidate>, clouds: await cloudCandidates(), prefs: await prefs());
    lastTimings['plan_total_ms'] = sw.elapsedMilliseconds;
    debugPrint('build-plan ${t.id}: ${p.kind.name} ${jsonEncode(lastTimings)}');
    return p;
  }

  /// A stable per-project folder name on build hosts (name + hash of the phone path).
  static String projectKey(Project p) {
    final base = p.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final h = sha1.convert(utf8.encode(p.localPath ?? p.name)).toString().substring(0, 8);
    return '$base-$h';
  }

  /// Starts the planned build; the caller attaches it to a terminal session.
  Future<BuildRun> start(Project project, String root, BuildTarget t, BuildPlan p) async {
    switch (p.kind) {
      case PlanKind.local:
        return BuildRun(
          target: t,
          place: BuildPlace.local,
          projectRoot: root,
          projectKey: projectKey(project),
          startLocal: (cmd, cwd) => LocalProcess.start(command: cmd, cwd: cwd),
        );
      case PlanKind.ssh:
        final store = AppServices.instance.ssh;
        final prof = (await store.get(p.hostId!))!;
        return BuildRun(
          target: t,
          place: BuildPlace.ssh,
          projectRoot: root,
          projectKey: projectKey(project),
          hostLabel: prof.label,
          connect: () => store.connect(prof),
        );
      case PlanKind.cloud:
      case PlanKind.none:
        throw StateError('no build environment selected');
    }
  }

  /// Targets of a phone project (root file names + small marker files).
  static List<BuildTarget> targetsOf(String root) {
    final names = Directory(root).existsSync() ? Directory(root).listSync().map((e) => e.path.split('/').last).toSet() : <String>{};
    return detectTargets(names, (n) => File('$root/$n').readAsStringSync());
  }
}
