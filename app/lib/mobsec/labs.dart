import 'learning_path.dart';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;

import '../linuxenv/linux_env.dart';
import 'progress.dart';

/// One lab of the catalogue (assets/mobsec/labs.json, written by labs/build_labs.py).
class Lab {
  final Map<String, dynamic> j;
  Lab(this.j);
  String get id => j['id'] as String;
  String title(String lang) => (j['title'] as Map)[lang] as String? ?? (j['title'] as Map)['en'] as String;
  String objective(String lang) => (j['objective'] as Map)[lang] as String? ?? '';
  List<String> steps(String lang) => ((j['steps'] as Map?)?[lang] as List? ?? const []).cast<String>();
  List<String> hints(String lang) => ((j['hints'] as Map?)?[lang] as List? ?? const []).cast<String>();
  /// The complete explanation (labs added from the evolution work have one), or ''.
  String solution(String lang) => (j['solution'] as Map?)?[lang] as String? ?? '';
  String get mode => j['mode'] as String;
  int get level => j['level'] as int;
  int get port => (j['port'] as int?) ?? 0;
  int get minutes => j['minutes'] as int;
  List<String> get skills => (j['skills'] as List).cast<String>();
  List<String> get tools => (j['tools'] as List).cast<String>();
  double get sizeKb => (j['size_kb'] as num).toDouble();
  bool get hasService => port > 0 || j['service'] == true;
}

/// Installs labs into the built-in Linux (/root/labs/<id>), starts their local services, resets
/// them, and checks flags. Everything is offline: archives are app assets, checked by SHA-256.
class LabManager extends ChangeNotifier {
  LabManager._();
  static final instance = LabManager._();

  List<Lab> labs = [];
  String? running; // lab id whose service is running

  Future<void> load() async {
    if (labs.isNotEmpty) return;
    final j = jsonDecode(await rootBundle.loadString('assets/mobsec/labs.json')) as Map<String, dynamic>;
    labs = [for (final l in j['labs'] as List) Lab(l as Map<String, dynamic>)];
    Progress.instance.catalogue = [for (final l in labs) (l.id, l.title('en'), l.skills, l.level)];
    Progress.instance.path = LearningPath.fromJson(await rootBundle.loadString('assets/mobsec/curriculum.json'));
    // The Labs tab may already be on screen, empty: it rebuilds only when told.
    notifyListeners();
    Progress.instance.notifyListeners();
  }

  Lab? byId(String id) => labs.where((l) => l.id == id).firstOrNull;

  String get _labsDir => p.join(LinuxEnv.instance.rootfs, 'root', 'labs');
  bool installed(Lab l) => Directory(p.join(_labsDir, l.id)).existsSync();

  /// Copies the archive into Linux, checks its SHA-256, extracts it, applies the lab's
  /// permissions. Also used to reset a lab: the folder is replaced by the original.
  Future<void> install(Lab l) async {
    final env = LinuxEnv.instance;
    if (!env.isReady) throw StateError('Linux is not installed yet');
    await stop(l);
    final data = (await rootBundle.load('assets/mobsec/${l.j['archive']}')).buffer.asUint8List();
    final digest = sha256.convert(data).toString();
    if (digest != l.j['archive_sha256']) throw StateError('lab archive ${l.id} is damaged');
    final tmp = File(p.join(env.rootfs, 'tmp', '${l.id}.tar.gz'));
    await tmp.parent.create(recursive: true);
    await tmp.writeAsBytes(data);
    var cmd = 'mkdir -p /root/labs && rm -rf /root/labs/${l.id} && tar xzf /tmp/${l.id}.tar.gz -C /root/labs && rm /tmp/${l.id}.tar.gz';
    for (final perm in (l.j['perms'] as List? ?? [])) {
      cmd += ' && chmod ${perm[1]} /root/labs/${l.id}/files/${perm[0]}';
    }
    final r = await env.run(cmd);
    if (r.exitCode != 0) throw StateError('install ${l.id}: ${r.stderr}');
    notifyListeners();
  }

  /// Starts the lab's services on 127.0.0.1 (installing the lab first if needed).
  Future<String> start(Lab l) async {
    if (!installed(l)) await install(l);
    Progress.instance.currentLab = CurrentLab(l.id, l.title('en'), 'running', l.port, l.mode);
    if (!l.hasService) {
      running = l.id;
      notifyListeners();
      return '';
    }
    // A service outlives the app's call (see below): stop the previous one first, or a second
    // Start would overwrite server.pid and leave the first server running, unreachable by stop.
    await LinuxEnv.instance.run('[ -f /root/labs/${l.id}/server.pid ] && kill \$(cat /root/labs/${l.id}/server.pid) 2>/dev/null; rm -f /root/labs/${l.id}/server.pid; true');
    // spawn, not run: run's proot kills the background server as soon as start.sh returns.
    await LinuxEnv.instance.spawn('sh /root/labs/${l.id}/start.sh');
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    final r = await LinuxEnv.instance.run('cat /root/labs/${l.id}/server.log');
    running = l.id;
    notifyListeners();
    return '${r.stdout}${r.stderr}';
  }

  Future<void> stop(Lab l) async {
    if (LinuxEnv.instance.isReady && l.hasService) {
      await LinuxEnv.instance.run('[ -f /root/labs/${l.id}/server.pid ] && kill \$(cat /root/labs/${l.id}/server.pid) 2>/dev/null; true');
    }
    if (running == l.id) running = null;
    if (Progress.instance.currentLab?.id == l.id) {
      Progress.instance.currentLab = CurrentLab(l.id, l.title('en'), 'stopped', l.port, l.mode);
    }
    notifyListeners();
  }

  Future<void> reset(Lab l) async {
    await install(l);
    if (l.hasService) await start(l);
  }

  /// Checks a flag offline against the stored SHA-256 (exact match after trimming spaces).
  bool checkFlag(Lab l, String flag) => sha256.convert(utf8.encode(flag.trim())).toString() == l.j['flag_sha256'];
}
