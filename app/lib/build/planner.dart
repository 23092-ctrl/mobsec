/// Where a build runs (Batch 11): local when every requirement is verified there, else an
/// eligible SSH host, else a configured cloud provider, else guidance. Pure: the inputs are probe
/// results, reachability and the user's settings, so every decision is unit-testable.
library;

import 'build_target.dart';
import 'capability.dart';

enum Reach { ok, noNetwork, noInternet, unreachable, authFailed, hostKeyChanged, probeFailed, notChecked }

/// Upload permission for a host: ask before the first upload; trusted = automatic fallback allowed.
enum Trust { ask, trusted }

class HostCandidate {
  final String id; // SSH profile id
  final String label; // user@host
  final Reach reach;
  final HostCapabilities? caps;
  final Trust trust;
  /// The error when the host was reached but checking it failed.
  final String error;
  const HostCandidate({required this.id, required this.label, required this.reach, this.caps, this.trust = Trust.ask, this.error = ''});
}

class CloudCandidate {
  final String id;
  final String label;
  final bool configured;
  final bool authenticated;
  final Set<String> targets; // target ids it supports
  final bool metered;
  final bool withinQuota;
  const CloudCandidate({required this.id, required this.label, this.configured = false, this.authenticated = false,
      this.targets = const {}, this.metered = true, this.withinQuota = true});
}

class BuildPrefs {
  final bool autoRemoteFallback; // may fall back to a trusted host without asking each time
  final bool preferRemote; // use a capable host even when local works
  final String? preferredHost;
  const BuildPrefs({this.autoRemoteFallback = true, this.preferRemote = false, this.preferredHost});
}

enum PlanKind { local, ssh, cloud, none }

class BuildPlan {
  final PlanKind kind;
  final String? hostId;
  final String where; // shown to the user
  /// The user must confirm before any project file is uploaded (first use of this destination,
  /// automatic fallback off, or a metered provider).
  final bool needsConsent;
  final bool metered;
  /// Why each environment was not chosen (local, every host, every provider).
  final List<String> reasons;
  /// What to do next when nothing can build (kind == none).
  final List<String> guidance;
  const BuildPlan(this.kind, {this.hostId, this.where = '', this.needsConsent = false, this.metered = false, this.reasons = const [], this.guidance = const []});
}

String _reachText(Reach r) => switch (r) {
      Reach.ok => 'reachable',
      Reach.noNetwork => 'no network connection',
      Reach.noInternet => 'network connected but no internet',
      Reach.unreachable => 'host unreachable',
      Reach.authFailed => 'authentication failed',
      Reach.hostKeyChanged => 'host key changed (refused)',
      Reach.probeFailed => 'connected, but checking its tools failed',
      Reach.notChecked => 'not checked',
    };

BuildPlan plan(BuildTarget t, {HostCapabilities? local, String localNote = '', List<HostCandidate> hosts = const [],
    List<CloudCandidate> clouds = const [], BuildPrefs prefs = const BuildPrefs()}) {
  final reasons = <String>[];
  final localMissing = local == null ? [localNote.isEmpty ? 'the phone\'s Linux is not set up' : localNote] : missingFor(t, local);
  final localOk = localMissing.isEmpty;
  if (!localOk) reasons.add('Phone: ${localMissing.join('; ')}');

  // Eligible hosts: reachable and verified able to build this target.
  final eligible = <HostCandidate>[];
  for (final h in hosts) {
    if (h.reach != Reach.ok) {
      reasons.add('${h.label}: ${_reachText(h.reach)}${h.error.isEmpty ? '' : ' (${h.error})'}');
      continue;
    }
    final miss = h.caps == null ? ['capabilities not checked'] : missingFor(t, h.caps!);
    if (miss.isEmpty) {
      eligible.add(h);
    } else {
      reasons.add('${h.label}: ${miss.join('; ')}');
    }
  }
  eligible.sort((a, b) {
    int score(HostCandidate h) => (h.id == prefs.preferredHost ? 0 : 2) + (h.trust == Trust.trusted ? 0 : 1);
    return score(a).compareTo(score(b));
  });

  if (localOk && !(prefs.preferRemote && eligible.isNotEmpty)) {
    return BuildPlan(PlanKind.local, where: 'phone', reasons: reasons);
  }
  if (eligible.isNotEmpty) {
    final h = eligible.first;
    return BuildPlan(PlanKind.ssh, hostId: h.id, where: h.label, needsConsent: h.trust != Trust.trusted || !prefs.autoRemoteFallback, reasons: reasons);
  }
  for (final c in clouds) {
    if (!c.configured) continue;
    if (!c.authenticated) {
      reasons.add('${c.label}: not signed in');
    } else if (!c.targets.contains(t.id)) {
      reasons.add('${c.label}: does not build ${t.label}');
    } else if (!c.withinQuota) {
      reasons.add('${c.label}: usage limit reached');
    } else {
      return BuildPlan(PlanKind.cloud, hostId: c.id, where: c.label, needsConsent: true, metered: c.metered, reasons: reasons);
    }
  }
  final guidance = <String>[];
  final net = hosts.map((h) => h.reach).toSet();
  if (net.contains(Reach.noNetwork) || net.contains(Reach.noInternet)) {
    guidance.add('Connect to Wi-Fi or mobile data, then retry: the build needs your remote computer.');
  }
  final osMissing = t.os != HostOs.any && !hosts.any((h) => h.caps?.hostOs == t.os);
  if (hosts.isEmpty || osMissing) {
    guidance.add(switch (t.os) {
      HostOs.macos => 'This target needs a Mac with Xcode. Add it as an SSH host (⋮ → Remote host).',
      HostOs.windows => 'This target needs a Windows computer with the tools installed, reachable over SSH (⋮ → Remote host).',
      _ => 'Add a computer that has ${t.tools.map((x) => x.label).join(', ')}${t.androidSdk ? ' and the Android SDK' : ''} as an SSH host (⋮ → Remote host).',
    });
  } else if (!net.contains(Reach.noNetwork)) {
    guidance.add('Install what is missing on one of your hosts, or add another host.');
  }
  if (!clouds.any((c) => c.configured)) guidance.add('No cloud build provider is configured: internet access alone does not provide a build machine.');
  if (local != null && localMissing.isNotEmpty && t.os == HostOs.any && !t.androidSdk && t.tools.every((x) => _alpineInstallable.contains(x.id))) {
    guidance.insert(0, 'Or install the missing tools on the phone from the toolbox, then retry.');
  }
  return BuildPlan(PlanKind.none, reasons: reasons, guidance: guidance);
}

/// Tools the phone's Alpine can install and run itself (musl builds exist).
const _alpineInstallable = {'node', 'npm', 'cc', 'cmake', 'cargo', 'go', 'java'};
