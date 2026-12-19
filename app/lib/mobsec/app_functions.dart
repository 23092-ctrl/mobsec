import 'dart:io';

import '../linuxenv/linux_env.dart';
import 'native.dart';
import 'labs.dart';
import 'progress.dart';
import 'toolbox.dart';

/// The read-only functions MOBSEC-SLM may ask for (docs/coach-protocol.md). They run here, in
/// app code, never in the model; each returns `key=value` facts, never invented.
class AppFunctions {
  static Future<String> run(String name, String arg, {required String lang}) async {
    switch (name) {
      case 'check_tool_compatibility':
        return _compat(arg);
      case 'get_environment_status':
        return _env();
      case 'list_installed_tools':
        final inst = (await Toolbox.instance.installed()).toList()..sort();
        return 'installed=${inst.join(',')}';
      case 'get_current_lab':
        final lab = Progress.instance.currentLab;
        return lab == null
            ? 'lab=none'
            : 'lab=${LabManager.instance.byId(lab.id) == null ? lab.id : shownId(LabManager.instance.byId(lab.id)!)} title="${lab.title}" status=${lab.status} port=${lab.port} mode=${lab.mode}';
      case 'get_learning_progress':
        final pr = Progress.instance;
        final step = pr.nextStep();
        final unit = step == null ? null : pr.path!.byId[step.unitId];
        if (step != null && unit != null) {
          // A lesson step still names the unit's next lab: the model's facts are about labs.
          final lab = step.labId ?? pr.path!.openLabs(unit, pr.evidence).firstOrNull ?? '';
          final l = LabManager.instance.byId(lab);
          final title = l == null ? lab : shownTitle(l, 'en');
          // An unsolved case: neither its id nor its unit's skill may name its category.
          final hidden = l != null && concealed(l);
          return 'solved=${pr.solvedAt.length} weakest=${hidden ? 'unknown' : unit.skill} next=${l == null ? lab : shownId(l)} next_title="$title"';
        }
        final p = pr.summary();
        return 'solved=${p.solved} weakest=${p.weakest} next=${p.nextId} next_title="${p.nextTitle}"';
      case 'search_documentation':
        final hits = MobsecNative.open().search(lang, arg, 5);
        for (final h in hits) {
          final id = (h as Map)['id'] as String;
          if (id.startsWith('tool:')) {
            final t = Toolbox.instance.byName(id.substring(5));
            if (t != null) return 'tool=${t.id} package=${t.package}';
          }
        }
        return 'tool=none';
    }
    return 'error=unknown_function';
  }

  static Future<String> _compat(String arg) async {
    final t = Toolbox.instance.byName(arg);
    if (t == null || !t.available) return 'tool=${arg.trim()} available=no';
    final inst = (await Toolbox.instance.installed()).contains(t.id);
    return 'tool=${t.id} available=yes package=${t.package} version=${t.version} size_mb=${t.sizeMb} '
        'installed=${inst ? 'yes' : 'no'} arch=aarch64';
  }

  static Future<bool> online() async {
    try {
      final r = await InternetAddress.lookup('dl-cdn.alpinelinux.org').timeout(const Duration(seconds: 2));
      return r.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<String> _env() async {
    final env = LinuxEnv.instance;
    var arch = 'aarch64', free = 0;
    if (env.isReady) {
      final u = await env.run('uname -m');
      if ((u.stdout as String).trim().isNotEmpty) arch = (u.stdout as String).trim();
      final df = await env.run("df -m / | awk 'NR==2{print \$4}'");
      free = int.tryParse((df.stdout as String).trim()) ?? 0;
    }
    final n = (await Toolbox.instance.installed()).length;
    return 'distro=Alpine 3.24 arch=$arch online=${await online() ? 'yes' : 'no'} free_mb=$free tools_installed=$n';
  }
}
