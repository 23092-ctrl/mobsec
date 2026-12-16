import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:xterm/xterm.dart';

import '../l10n.dart';
import '../linuxenv/linux_env.dart';
import '../run/runner.dart';
import '../run/terminal_session.dart';
import '../ui/home_screen.dart';
import '../ui/linux_env_screen.dart';
import '../ui/theme/ide_theme.dart';
import '../ui/workbench/bottom_panel.dart' show ideTerminalTheme;
import 'coach_service.dart';
import 'labs.dart';
import 'lessons.dart';
import 'progress.dart';
import 'toolbox.dart';

String get _lang => appLanguage.value == 'fr' ? 'fr' : 'en';

/// MOBSEC's colours: MobCode's dark panels, with a signal green of its own.
class Ms {
  static const green = Color(0xFF3DDC97);
  static const greenSoft = Color(0xFF1F3A30);
  static Color mode(String m) => m == 'guided' ? Ide.success : (m == 'semi-guided' ? Ide.warning : Ide.error);
  static String modeName(String m) => switch (m) {
        'guided' => tr('Guided', 'Guidé'),
        'semi-guided' => tr('Semi-guided', 'Semi-guidé'),
        _ => tr('Unguided', 'Libre'),
      };
}

/// The app shell: no account, no gate. Every tab works offline.
class MobsecShell extends StatefulWidget {
  const MobsecShell({super.key});
  @override
  State<MobsecShell> createState() => _MobsecShellState();
}

class _MobsecShellState extends State<MobsecShell> {
  int tab = 0;

  @override
  void initState() {
    super.initState();
    Future.wait([LabManager.instance.load(), Toolbox.instance.load(), Progress.instance.load()]).then((_) {
      if (mounted) setState(() {});
    });
    CoachService.instance.init();
  }

  void go(int t) => setState(() => tab = t);

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeTab(go: go),
      const LearnTab(),
      const LabsTab(),
      const CoachTab(),
      const HomeScreen(), // MobCode workstation: editor, terminal, files
      const ProfileTab(),
    ];
    return Scaffold(
      backgroundColor: Ide.editor,
      body: SafeArea(child: IndexedStack(index: tab, children: pages)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: go,
        backgroundColor: Ide.panel,
        indicatorColor: Ms.greenSoft,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
          NavigationDestination(icon: const Icon(Icons.home_outlined), label: tr('Home', 'Accueil')),
          NavigationDestination(icon: const Icon(Icons.route_outlined), label: tr('Learn', 'Apprendre')),
          NavigationDestination(icon: const Icon(Icons.flag_outlined), label: 'Labs'),
          NavigationDestination(icon: const Icon(Icons.psychology_outlined), label: 'Coach'),
          NavigationDestination(icon: const Icon(Icons.terminal), label: tr('Workstation', 'Poste')),
          NavigationDestination(icon: const Icon(Icons.person_outline), label: tr('Profile', 'Profil')),
        ],
      ),
    );
  }
}

Widget _card({required Widget child, VoidCallback? onTap, Color? border}) => Card(
      color: Ide.panel,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: border ?? Ide.divider)),
      child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(10), child: Padding(padding: const EdgeInsets.all(14), child: child)),
    );

Widget _chip(String text, Color c) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20), border: Border.all(color: c.withValues(alpha: 0.6))),
      child: Text(text, style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w600)),
    );

// ---- Home ------------------------------------------------------------------------------------------

class HomeTab extends StatelessWidget {
  final void Function(int) go;
  const HomeTab({super.key, required this.go});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Progress.instance, LinuxEnv.instance, LabManager.instance]),
      builder: (context, _) {
        final s = Progress.instance.summary();
        final next = LabManager.instance.byId(s.nextId);
        final env = LinuxEnv.instance;
        return ListView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(children: [
                const Icon(Icons.shield_moon_outlined, color: Ms.green, size: 30),
                const SizedBox(width: 10),
                const Text('MOBSEC', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 2, color: Ide.text)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(tr('Learn cybersecurity on your phone. Offline, no account.', 'Apprends la cybersécurité sur ton téléphone. Hors ligne, sans compte.'),
                  style: const TextStyle(color: Ide.textMuted)),
            ),
            const SizedBox(height: 8),
            if (!env.isReady)
              _card(
                border: Ide.warning,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LinuxEnvScreen())),
                child: Row(children: [
                  const Icon(Icons.download_outlined, color: Ide.warning),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Text(tr('Set up your Linux (Alpine, about 4 MB, once). Labs run inside it.',
                          'Installe ton Linux (Alpine, environ 4 Mo, une fois). Les labs tournent dedans.'))),
                ]),
              ),
            if (next != null)
              _card(
                border: Ms.green,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LabScreen(lab: next))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('NEXT FOR YOU', 'POUR TOI ENSUITE'), style: Ide.label),
                  const SizedBox(height: 6),
                  Text(next.title(_lang), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(
                      tr('Chosen from your skills: ${s.weakest} needs the most practice.',
                          'Choisi d\'après tes compétences : ${s.weakest} demande le plus d\'entraînement.'),
                      style: const TextStyle(color: Ide.textMuted)),
                ]),
              ),
            _card(
              onTap: () => go(3),
              child: Row(children: [
                const Icon(Icons.psychology_outlined, color: Ms.green),
                const SizedBox(width: 12),
                Expanded(
                    child: Text(tr('Ask the coach: commands, errors, tools. It runs on your phone.',
                        'Demande au coach : commandes, erreurs, outils. Il tourne sur ton téléphone.'))),
              ]),
            ),
            _card(
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                _stat('${Progress.instance.solvedAt.length}', tr('labs solved', 'labs résolus')),
                _stat('${Progress.instance.lessons.length}', tr('lessons', 'leçons')),
                _stat('${Progress.instance.achievements.length}', tr('achievements', 'succès')),
              ]),
            ),
          ],
        );
      },
    );
  }

  Widget _stat(String n, String label) => Column(children: [
        Text(n, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Ms.green)),
        Text(label, style: const TextStyle(color: Ide.textMuted, fontSize: 12)),
      ]);
}

// ---- Learn -----------------------------------------------------------------------------------------

const _levels = [
  ('Absolute beginner', 'Grand débutant'),
  ('Linux and networking', 'Linux et réseau'),
  ('Programming and security basics', 'Programmation et bases de la sécurité'),
  ('Web security', 'Sécurité web'),
  ('Network security', 'Sécurité réseau'),
  ('System security', 'Sécurité système'),
  ('Forensics and SOC', 'Investigation et SOC'),
  ('Advanced', 'Avancé'),
];

class LearnTab extends StatelessWidget {
  const LearnTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Progress.instance,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          for (var lv = 0; lv < _levels.length; lv++) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Text('${tr('LEVEL', 'NIVEAU')} $lv · ${tr(_levels[lv].$1, _levels[lv].$2).toUpperCase()}', style: Ide.label),
            ),
            for (final l in lessons.where((l) => l.level == lv))
              _card(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LessonScreen(lesson: l))),
                child: Row(children: [
                  Icon(Progress.instance.lessons.contains(l.id) ? Icons.check_circle : Icons.menu_book_outlined,
                      color: Progress.instance.lessons.contains(l.id) ? Ms.green : Ide.textMuted),
                  const SizedBox(width: 12),
                  Expanded(child: Text(l.title[_lang]!, style: const TextStyle(fontWeight: FontWeight.w600))),
                  _chip(tr('Lesson', 'Leçon'), Ide.info),
                ]),
              ),
            for (final lab in LabManager.instance.labs.where((x) => x.level == lv))
              _card(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LabScreen(lab: lab))),
                child: Row(children: [
                  Icon(Progress.instance.solvedAt.containsKey(lab.id) ? Icons.flag : Icons.flag_outlined,
                      color: Progress.instance.solvedAt.containsKey(lab.id) ? Ms.green : Ide.textMuted),
                  const SizedBox(width: 12),
                  Expanded(child: Text(lab.title(_lang), style: const TextStyle(fontWeight: FontWeight.w600))),
                  _chip(Ms.modeName(lab.mode), Ms.mode(lab.mode)),
                ]),
              ),
            if (!lessons.any((l) => l.level == lv) && !LabManager.instance.labs.any((x) => x.level == lv))
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(tr('Coming in a lab pack.', 'Arrive dans un pack de labs.'), style: const TextStyle(color: Ide.textFaint)),
              ),
          ],
        ],
      ),
    );
  }
}

class LessonScreen extends StatefulWidget {
  final Lesson lesson;
  const LessonScreen({super.key, required this.lesson});
  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  int? picked;

  @override
  Widget build(BuildContext context) {
    final l = widget.lesson;
    final q = l.quiz[_lang]!;
    final lab = LabManager.instance.byId(l.lab);
    return Scaffold(
      backgroundColor: Ide.editor,
      appBar: AppBar(title: Text(l.title[_lang]!), backgroundColor: Ide.panel),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(l.intro[_lang]!, style: const TextStyle(fontSize: 15, height: 1.5)),
        const SizedBox(height: 16),
        Text(tr('COMMANDS', 'COMMANDES'), style: Ide.label),
        for (final (c, what) in l.commands[_lang]!)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(c, style: const TextStyle(fontFamily: Ide.codeFont, color: Ms.green)),
            subtitle: Text(what),
            trailing: IconButton(
              icon: const Icon(Icons.copy, size: 18),
              onPressed: () => Clipboard.setData(ClipboardData(text: c)),
            ),
          ),
        const SizedBox(height: 12),
        Text(tr('CHECK YOURSELF', 'VÉRIFIE-TOI'), style: Ide.label),
        const SizedBox(height: 6),
        Text(q.q, style: const TextStyle(fontWeight: FontWeight.w600)),
        for (var i = 0; i < q.options.length; i++)
          RadioListTile<int>(
            value: i,
            groupValue: picked,
            onChanged: (v) {
              setState(() => picked = v);
              if (v == q.answer) Progress.instance.lessonRead(l.id);
            },
            title: Text(q.options[i]),
          ),
        if (picked != null)
          Text(picked == q.answer ? '✓ ${q.why}' : tr('Not quite. Try again.', 'Pas tout à fait. Réessaie.'),
              style: TextStyle(color: picked == q.answer ? Ms.green : Ide.warning)),
        const SizedBox(height: 16),
        if (lab != null)
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: Ms.green, foregroundColor: Colors.black),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LabScreen(lab: lab))),
            icon: const Icon(Icons.flag),
            label: Text(tr('Practise: ${lab.title('en')}', 'S\'entraîner : ${lab.title('fr')}')),
          ),
      ]),
    );
  }
}

// ---- Labs ------------------------------------------------------------------------------------------

class LabsTab extends StatelessWidget {
  const LabsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([LabManager.instance, Progress.instance]),
      builder: (context, _) => ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(tr('Every lab runs on your phone, on 127.0.0.1. No internet needed.', 'Chaque lab tourne sur ton téléphone, sur 127.0.0.1. Pas besoin d\'internet.'),
                style: const TextStyle(color: Ide.textMuted)),
          ),
          for (final lab in LabManager.instance.labs)
            _card(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LabScreen(lab: lab))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(lab.title(_lang), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                  if (Progress.instance.solvedAt.containsKey(lab.id)) const Icon(Icons.flag, color: Ms.green),
                ]),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  _chip(Ms.modeName(lab.mode), Ms.mode(lab.mode)),
                  _chip('${tr('level', 'niveau')} ${lab.level}', Ide.info),
                  _chip('~${lab.minutes} min', Ide.textMuted),
                  _chip('${lab.sizeKb} KB', Ide.textMuted),
                  if (LabManager.instance.running == lab.id) _chip(tr('running', 'en marche'), Ms.green),
                ]),
              ]),
            ),
        ],
      ),
    );
  }
}

class LabScreen extends StatefulWidget {
  final Lab lab;
  const LabScreen({super.key, required this.lab});
  @override
  State<LabScreen> createState() => _LabScreenState();
}

class _LabScreenState extends State<LabScreen> {
  final flag = TextEditingController();
  int hintsShown = 0;
  String? message, log;
  bool working = false;

  Future<void> _do(Future<void> Function() f) async {
    setState(() => working = true);
    try {
      await f();
    } catch (e) {
      message = '$e';
    }
    if (mounted) setState(() => working = false);
  }

  Future<void> _check() async {
    final lab = widget.lab;
    if (LabManager.instance.checkFlag(lab, flag.text)) {
      final newly = await Progress.instance.solved(lab.id, lab.skills, mode: lab.mode);
      message = tr('Correct! Lab solved.', 'Correct ! Lab résolu.') + (newly.isEmpty ? '' : '  🏅 ${newly.join(', ')}');
    } else {
      await Progress.instance.wrongFlag(lab.id, lab.skills);
      message = tr('Incorrect flag. Flags look like MOBSEC{...}.', 'Drapeau incorrect. Les drapeaux ont la forme MOBSEC{...}.');
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final lab = widget.lab;
    final mgr = LabManager.instance;
    final steps = lab.steps(_lang), hints = lab.hints(_lang);
    return Scaffold(
      backgroundColor: Ide.editor,
      appBar: AppBar(title: Text(lab.title(_lang)), backgroundColor: Ide.panel),
      body: ListenableBuilder(
        listenable: Listenable.merge([mgr, LinuxEnv.instance]),
        builder: (context, _) => ListView(padding: const EdgeInsets.all(16), children: [
          Wrap(spacing: 6, children: [
            _chip(Ms.modeName(lab.mode), Ms.mode(lab.mode)),
            for (final s in lab.skills) _chip(s, Ide.info),
            if (lab.hasService) _chip('127.0.0.1:${lab.port}', Ide.textMuted),
          ]),
          const SizedBox(height: 12),
          Text(lab.objective(_lang), style: const TextStyle(fontSize: 15, height: 1.5)),
          const SizedBox(height: 6),
          Text(tr('Files: /root/labs/${lab.id}/files', 'Fichiers : /root/labs/${lab.id}/files'),
              style: const TextStyle(fontFamily: Ide.codeFont, color: Ide.textMuted, fontSize: 12)),
          if (lab.tools.isNotEmpty)
            Text('${tr('Tools', 'Outils')}: ${lab.tools.join(', ')}', style: const TextStyle(color: Ide.textMuted, fontSize: 12)),
          const SizedBox(height: 12),
          if (!LinuxEnv.instance.isReady)
            Text(tr('Set up Linux from Home first.', 'Installe d\'abord Linux depuis l\'accueil.'), style: const TextStyle(color: Ide.warning))
          else
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Ms.green, foregroundColor: Colors.black),
                onPressed: working ? null : () => _do(() async => log = await mgr.start(lab)),
                icon: const Icon(Icons.play_arrow),
                label: Text(mgr.installed(lab) ? tr('Start', 'Démarrer') : tr('Install & start', 'Installer et démarrer')),
              ),
              OutlinedButton.icon(
                onPressed: working || !mgr.installed(lab) ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => LabTerminal(lab: lab))),
                icon: const Icon(Icons.terminal),
                label: Text(tr('Terminal', 'Terminal')),
              ),
              OutlinedButton.icon(
                onPressed: working || !mgr.installed(lab) ? null : () => _do(() async {
                  await mgr.reset(lab);
                  message = tr('Lab reset to its starting state.', 'Lab remis à son état de départ.');
                }),
                icon: const Icon(Icons.restart_alt),
                label: Text(tr('Reset', 'Réinitialiser')),
              ),
            ]),
          if (working) const Padding(padding: EdgeInsets.all(8), child: LinearProgressIndicator(color: Ms.green)),
          if (steps.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(tr('STEPS', 'ÉTAPES'), style: Ide.label),
            for (var i = 0; i < steps.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text('${i + 1}. ${steps[i]}', style: const TextStyle(height: 1.4)),
              ),
          ],
          if (hints.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(tr('HINTS', 'INDICES'), style: Ide.label),
            for (var i = 0; i < hintsShown && i < hints.length; i++) Text('💡 ${hints[i]}'),
            if (hintsShown < hints.length)
              TextButton(
                onPressed: () {
                  setState(() => hintsShown++);
                  Progress.instance.hintUsed(lab.id);
                },
                child: Text(tr('Show a hint', 'Voir un indice')),
              ),
          ],
          if (lab.mode == 'unguided')
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(tr('Unguided: no steps, no hints. The coach answers only what you ask.',
                  'Libre : ni étapes, ni indices. Le coach répond seulement à ce que tu demandes.'), style: const TextStyle(color: Ide.textMuted)),
            ),
          const SizedBox(height: 20),
          Text(tr('SUBMIT THE FLAG', 'SOUMETS LE DRAPEAU'), style: Ide.label),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: TextField(
                controller: flag,
                style: const TextStyle(fontFamily: Ide.codeFont),
                decoration: const InputDecoration(hintText: 'MOBSEC{...}', border: OutlineInputBorder(), isDense: true),
                onSubmitted: (_) => _check(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: _check, child: Text(tr('Check', 'Vérifier'))),
          ]),
          if (message != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(message!, style: TextStyle(color: message!.startsWith('Correct') ? Ms.green : Ide.warning)),
            ),
          Text(tr('Checked on your phone, offline.', 'Vérifié sur ton téléphone, hors ligne.'),
              style: const TextStyle(color: Ide.textFaint, fontSize: 11)),
        ]),
      ),
    );
  }
}

/// A shell in the lab's folder, in the built-in Linux (MobCode's terminal).
class LabTerminal extends StatefulWidget {
  final Lab lab;
  const LabTerminal({super.key, required this.lab});
  @override
  State<LabTerminal> createState() => _LabTerminalState();
}

class _LabTerminalState extends State<LabTerminal> {
  late final TerminalSession session;

  @override
  void initState() {
    super.initState();
    session = TerminalSession(widget.lab.id);
    final dir = p.join(LinuxEnv.instance.rootfs, 'root', 'labs', widget.lab.id, 'files');
    try {
      session.attach(LocalProcess.start(cwd: dir));
    } catch (e) {
      session.fail(e);
    }
  }

  @override
  void dispose() {
    session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Ide.editor,
        appBar: AppBar(title: Text('${widget.lab.id} · terminal'), backgroundColor: Ide.panel),
        body: SafeArea(
          child: TerminalView(session.terminal, theme: ideTerminalTheme, textStyle: const TerminalStyle(fontSize: 13, fontFamily: Ide.codeFont)),
        ),
      );
}

// ---- Coach -----------------------------------------------------------------------------------------

class CoachTab extends StatefulWidget {
  const CoachTab({super.key});
  @override
  State<CoachTab> createState() => _CoachTabState();
}

class _CoachTabState extends State<CoachTab> {
  final input = TextEditingController();
  final scroll = ScrollController();

  void _send([String? text]) {
    final t = (text ?? input.text).trim();
    if (t.isEmpty) return;
    input.clear();
    final lab = LabManager.instance.running ?? 'none';
    CoachService.instance.ask(t, screen: lab == 'none' ? 'home' : 'lab', lab: lab).then((_) {
      if (scroll.hasClients) scroll.animateTo(scroll.position.maxScrollExtent + 200, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = CoachService.instance;
    final suggestions = [
      tr('How do I install nmap?', 'Comment installer nmap ?'),
      tr('sh: dig: not found', 'sh: dig: not found'),
      tr('What is DNS?', 'C\'est quoi le DNS ?'),
      tr('What should I learn next?', 'Que dois-je apprendre ensuite ?'),
    ];
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Column(children: [
        Container(
          width: double.infinity,
          color: Ide.panel,
          padding: const EdgeInsets.all(10),
          child: Text(
            c.error != null
                ? tr('Coach unavailable: ${c.error}', 'Coach indisponible : ${c.error}')
                : c.ready
                    ? tr('MOBSEC-SLM · runs on this phone · no internet', 'MOBSEC-SLM · tourne sur ce téléphone · sans internet')
                    : tr('Loading the coach…', 'Chargement du coach…'),
            style: const TextStyle(color: Ide.textMuted, fontSize: 12),
          ),
        ),
        Expanded(
          child: c.messages.isEmpty
              ? ListView(padding: const EdgeInsets.all(16), children: [
                  Text(tr('Ask about a command, an error, a tool or a concept.', 'Pose une question sur une commande, une erreur, un outil ou une notion.'),
                      style: const TextStyle(color: Ide.textMuted)),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final s in suggestions) ActionChip(label: Text(s), onPressed: c.ready ? () => _send(s) : null),
                  ]),
                ])
              : ListView.builder(
                  controller: scroll,
                  padding: const EdgeInsets.all(12),
                  itemCount: c.messages.length + (c.busy ? 1 : 0),
                  itemBuilder: (context, i) {
                    if (i == c.messages.length) {
                      return const Padding(padding: EdgeInsets.all(8), child: LinearProgressIndicator(color: Ms.green));
                    }
                    return _bubble(c.messages[i]);
                  },
                ),
        ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: input,
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(hintText: tr('Ask the coach…', 'Demande au coach…'), border: const OutlineInputBorder(), isDense: true),
                onSubmitted: (_) => _send(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(onPressed: c.ready && !c.busy ? _send : null, icon: const Icon(Icons.send)),
          ]),
        ),
      ]),
    );
  }

  Widget _bubble(CoachMessage m) {
    final c = CoachService.instance;
    final (label, color) = switch (m.source) {
      'documented' => (tr('From the documentation', 'D\'après la documentation'), Ide.info),
      'system' => (tr('What the app did', 'Ce qu\'a fait l\'application'), Ide.warning),
      _ => ('MOBSEC-SLM', Ms.green),
    };
    return Align(
      alignment: m.user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(10),
        constraints: const BoxConstraints(maxWidth: 520),
        decoration: BoxDecoration(
          color: m.user ? Ide.accentSoft : Ide.panel,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: m.user ? Ide.accentSoft : color.withValues(alpha: 0.5)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (!m.user) Padding(padding: const EdgeInsets.only(bottom: 4), child: _chip(label, color)),
          if (m.call != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('⚙ ${m.call}', style: const TextStyle(fontFamily: Ide.codeFont, fontSize: 11, color: Ide.textFaint)),
            ),
          SelectableText(m.text, style: const TextStyle(height: 1.4)),
          if (m.propose != null) ...[
            const SizedBox(height: 8),
            Row(children: [
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Ms.green, foregroundColor: Colors.black),
                onPressed: c.busy ? null : () => c.confirm(m),
                child: Text(tr('Yes, ${m.propose}', 'Oui, ${m.propose}')),
              ),
              const SizedBox(width: 8),
              TextButton(onPressed: () => c.decline(m), child: Text(tr('No', 'Non'))),
            ]),
          ],
        ]),
      ),
    );
  }
}

// ---- Profile and toolbox ---------------------------------------------------------------------------

class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context) {
    final names = {
      'first_lesson': tr('First lesson', 'Première leçon'),
      'first_lab': tr('First lab solved', 'Premier lab résolu'),
      'first_unguided': tr('First unguided challenge', 'Premier défi libre'),
      'five_labs': tr('Five labs', 'Cinq labs'),
      'clean_solve': tr('Solved with no hint and no wrong flag', 'Résolu sans indice ni erreur'),
    };
    return ListenableBuilder(
      listenable: Progress.instance,
      builder: (context, _) => ListView(padding: const EdgeInsets.symmetric(vertical: 12), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(tr('Stored on this phone only. No account needed.', 'Enregistré sur ce téléphone uniquement. Aucun compte nécessaire.'),
              style: const TextStyle(color: Ide.textMuted)),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 4), child: Text(tr('SKILLS', 'COMPÉTENCES'), style: Ide.label)),
        for (final s in Progress.skills)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(children: [
              SizedBox(width: 100, child: Text(s)),
              Expanded(
                child: LinearProgressIndicator(
                  value: Progress.instance.skill[s]!.pKnown,
                  color: Ms.green,
                  backgroundColor: Ide.panelHigh,
                  minHeight: 8,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 92,
                child: Text(
                  Progress.instance.skill[s]!.uncertain
                      ? tr('few data', 'peu de données')
                      : '${(Progress.instance.skill[s]!.pKnown * 100).round()}%',
                  style: const TextStyle(color: Ide.textMuted, fontSize: 12),
                ),
              ),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
              tr('Estimated with Bayesian Knowledge Tracing from your labs: solved labs raise it, wrong flags lower it.',
                  'Estimé par Bayesian Knowledge Tracing à partir de tes labs : les labs résolus l\'augmentent, les mauvais drapeaux le baissent.'),
              style: const TextStyle(color: Ide.textFaint, fontSize: 11)),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 4), child: Text(tr('ACHIEVEMENTS', 'SUCCÈS'), style: Ide.label)),
        if (Progress.instance.achievements.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(tr('None yet.', 'Aucun pour l\'instant.'), style: const TextStyle(color: Ide.textFaint))),
        for (final a in Progress.instance.achievements) ListTile(leading: const Text('🏅', style: TextStyle(fontSize: 20)), title: Text(names[a] ?? a)),
        _card(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ToolboxScreen())),
          child: Row(children: [
            const Icon(Icons.handyman_outlined, color: Ms.green),
            const SizedBox(width: 12),
            Expanded(child: Text(tr('Toolbox: security tools for your phone', 'Boîte à outils : outils de sécurité pour ton téléphone'))),
            const Icon(Icons.chevron_right),
          ]),
        ),
      ]),
    );
  }
}

class ToolboxScreen extends StatefulWidget {
  const ToolboxScreen({super.key});
  @override
  State<ToolboxScreen> createState() => _ToolboxScreenState();
}

class _ToolboxScreenState extends State<ToolboxScreen> {
  Set<String> installed = {};
  String? busy, message;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    installed = await Toolbox.instance.installed();
    if (mounted) setState(() {});
  }

  Future<void> _install(Tool t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(tr('Install ${t.id}?', 'Installer ${t.id} ?')),
        content: Text(tr('Package ${t.package} ${t.version}, ${t.sizeMb} MB, from Alpine 3.24 (aarch64).',
            'Paquet ${t.package} ${t.version}, ${t.sizeMb} Mo, depuis Alpine 3.24 (aarch64).')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Cancel', 'Annuler'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Install', 'Installer'))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => busy = t.id);
    final (done, out) = await Toolbox.instance.install(t);
    message = done ? tr('${t.id} installed and verified.', '${t.id} installé et vérifié.') : out;
    busy = null;
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final tools = Toolbox.instance.tools;
    return Scaffold(
      backgroundColor: Ide.editor,
      appBar: AppBar(title: Text(tr('Toolbox', 'Boîte à outils')), backgroundColor: Ide.panel),
      body: ListView(children: [
        if (message != null) Padding(padding: const EdgeInsets.all(12), child: Text(message!, style: const TextStyle(color: Ms.green))),
        for (final t in tools)
          ListTile(
            title: Text(t.id, style: const TextStyle(fontFamily: Ide.codeFont, fontWeight: FontWeight.w700)),
            subtitle: Text(t.available ? '${t.category} · ${t.package} ${t.version} · ${t.sizeMb} MB' : tr('${t.category} · not available for this phone', '${t.category} · non disponible pour ce téléphone'),
                style: const TextStyle(fontSize: 12)),
            trailing: installed.contains(t.id)
                ? const Icon(Icons.check_circle, color: Ms.green)
                : !t.available
                    ? const Icon(Icons.block, color: Ide.textFaint)
                    : busy == t.id
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : TextButton(onPressed: busy == null && LinuxEnv.instance.isReady ? () => _install(t) : null, child: Text(tr('Install', 'Installer'))),
          ),
      ]),
    );
  }
}
