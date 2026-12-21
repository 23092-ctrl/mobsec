/// The one Build action (Batch 11): choose a target, see where it will build and why, consent to
/// a first upload, and follow the build in the existing terminal.
library;

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../run/terminal_session.dart';
import '../ui/theme/ide_theme.dart';
import '../workspace/projects.dart';
import 'build_service.dart';
import 'build_target.dart';
import 'planner.dart';
import 'remote_build.dart';

/// Lets the user pick one of the project's targets, then builds it.
Future<void> pickAndBuild(BuildContext context, Project project, String root,
    {required void Function(TerminalSession) addSession, required VoidCallback openRemoteHost}) async {
  final targets = BuildService.targetsOf(root);
  if (targets.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr(
        'No buildable project detected (Flutter, Gradle, npm build script, CMake, Cargo or Go).',
        'Aucun projet compilable détecté (Flutter, Gradle, script npm build, CMake, Cargo ou Go).'))));
    return;
  }
  final t = await showModalBottomSheet<BuildTarget>(
    context: context,
    builder: (ctx) => SafeArea(
      child: ListView(shrinkWrap: true, children: [
        Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 8), child: Text(tr('Build', 'Compiler'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
        for (final t in targets)
          ListTile(leading: const Icon(Icons.construction_rounded), title: Text(t.label), subtitle: Text(t.project), onTap: () => Navigator.pop(ctx, t)),
      ]),
    ),
  );
  if (t == null || !context.mounted) return;
  await adaptiveBuild(context, project, root, t, addSession: addSession, openRemoteHost: openRemoteHost);
}

Future<void> adaptiveBuild(BuildContext context, Project project, String root, BuildTarget t,
    {required void Function(TerminalSession) addSession, required VoidCallback openRemoteHost}) async {
  final svc = BuildService.instance;
  while (true) {
    if (!context.mounted) return;
    final plan = await showDialog<BuildPlan>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _Checking(svc.planFor(t)),
    );
    if (plan == null || !context.mounted) return;
    final action = await showDialog<String>(context: context, builder: (ctx) => _PlanDialog(t, plan));
    if (!context.mounted) return;
    switch (action) {
      case 'retry':
        svc.invalidate();
        continue;
      case 'network':
        await svc.openNetworkSettings();
        return;
      case 'host':
        openRemoteHost();
        return;
      case 'build':
        if (plan.kind == PlanKind.ssh && plan.needsConsent) {
          final ok = await _consent(context, root, plan);
          if (ok != true || !context.mounted) return;
        }
        final run = await svc.start(project, root, t, plan);
        final s = TerminalSession('${tr('Build', 'Compiler')} · ${t.label}')..cwd = root;
        s.attach(run, banner: plan.kind == PlanKind.local
            ? tr('[Phone · Linux] ${t.command}', '[Téléphone · Linux] ${t.command}')
            : tr('[SSH host ${plan.where}] ${t.command}', '[Hôte SSH ${plan.where}] ${t.command}'));
        addSession(s);
        return;
      default:
        return;
    }
  }
}

class _Checking extends StatelessWidget {
  final Future<BuildPlan> future;
  const _Checking(this.future);
  @override
  Widget build(BuildContext context) => FutureBuilder<BuildPlan>(
        future: future,
        builder: (ctx, snap) {
          if (snap.hasData || snap.hasError) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (Navigator.of(ctx).canPop()) Navigator.of(ctx).pop(snap.data ?? const BuildPlan(PlanKind.none, guidance: ['The environment check failed.']));
            });
          }
          return AlertDialog(
            content: Row(children: [
              const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
              const SizedBox(width: 16),
              Expanded(child: Text(tr('Checking where this can be built (phone, then your SSH hosts)…', 'Vérification de l\'endroit où compiler (téléphone, puis tes hôtes SSH)…'))),
            ]),
          );
        },
      );
}

class _PlanDialog extends StatelessWidget {
  final BuildTarget t;
  final BuildPlan plan;
  const _PlanDialog(this.t, this.plan);

  @override
  Widget build(BuildContext context) {
    final none = plan.kind == PlanKind.none;
    final network = plan.reasons.any((r) => r.contains('no network') || r.contains('no internet')) ||
        plan.guidance.any((g) => g.startsWith('Connect to Wi-Fi'));
    return AlertDialog(
      scrollable: true,
      icon: Icon(none ? Icons.cloud_off_rounded : (plan.kind == PlanKind.local ? Icons.phone_android : Icons.dns_outlined),
          color: none ? Ide.warning : Ide.success),
      title: Text(none ? tr('No place to build this yet', 'Aucun endroit pour compiler cela') : '${t.project} · ${t.label}'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (!none)
          Text(switch (plan.kind) {
            PlanKind.local => tr('Builds on this phone.', 'Compile sur ce téléphone.'),
            PlanKind.ssh => tr('Builds on your computer ${plan.where} over SSH: the project is uploaded (secrets excluded), built there, and the result comes back here.',
                'Compile sur ton ordinateur ${plan.where} en SSH : le projet y est envoyé (secrets exclus), compilé, et le résultat revient ici.'),
            PlanKind.cloud => tr('Builds on ${plan.where}${plan.metered ? ' (this may be billed by the provider)' : ''}.',
                'Compile sur ${plan.where}${plan.metered ? ' (peut être facturé par le fournisseur)' : ''}.'),
            PlanKind.none => '',
          }),
        for (final g in plan.guidance) Padding(padding: const EdgeInsets.only(top: 6), child: Text('• $g')),
        if (plan.reasons.isNotEmpty)
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(tr('Details', 'Détails'), style: const TextStyle(fontSize: 13)),
              children: [for (final r in plan.reasons) Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(r, style: const TextStyle(fontSize: 12.5, color: Ide.textMuted))))],
            ),
          ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel', 'Annuler'))),
        if (none && network) TextButton(onPressed: () => Navigator.pop(context, 'network'), child: Text(tr('Network settings', 'Réseau'))),
        if (none) TextButton(onPressed: () => Navigator.pop(context, 'host'), child: Text(tr('Remote host', 'Hôte distant'))),
        if (none) FilledButton(onPressed: () => Navigator.pop(context, 'retry'), child: Text(tr('Retry', 'Réessayer'))),
        if (!none) FilledButton(onPressed: () => Navigator.pop(context, 'build'), child: Text(tr('Build', 'Compiler'))),
      ],
    );
  }
}

/// First upload to a host (or automatic fallback off): what is sent, what is withheld, and
/// whether to trust the host for later automatic builds.
Future<bool?> _consent(BuildContext context, String root, BuildPlan plan) async {
  final scan = await scanProject(root);
  if (!context.mounted) return false;
  var trust = false;
  final withheld = scan.withheld.entries.where((e) => !e.value.startsWith('generated')).toList();
  return showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        scrollable: true,
        icon: const Icon(Icons.upload_rounded),
        title: Text(tr('Upload this project to ${plan.where}?', 'Envoyer ce projet à ${plan.where} ?')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('${scan.files.length} files, ${(scan.bytes / 1024).toStringAsFixed(0)} KB, over an encrypted SSH connection to a host whose key MOBSEC pinned on first use.',
              '${scan.files.length} fichiers, ${(scan.bytes / 1024).toStringAsFixed(0)} Ko, par une connexion SSH chiffrée vers un hôte dont MOBSEC a mémorisé la clé.')),
          if (withheld.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(tr('Not uploaded:', 'Non envoyés :'), style: const TextStyle(fontWeight: FontWeight.w600)),
            for (final e in withheld.take(12)) Text('• ${e.key} (${e.value})', style: const TextStyle(fontSize: 12.5)),
          ],
          const SizedBox(height: 8),
          Text(tr('The check for secrets is a heuristic: review the project if it holds other sensitive files.',
              'La recherche de secrets est une heuristique : vérifie le projet s\'il contient d\'autres fichiers sensibles.'),
              style: const TextStyle(fontSize: 12, color: Ide.textMuted)),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: trust,
            onChanged: (v) => set(() => trust = v ?? false),
            title: Text(tr('Trust this host for automatic builds', 'Faire confiance à cet hôte pour les compilations automatiques'), style: const TextStyle(fontSize: 13.5)),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel', 'Annuler'))),
          FilledButton(
            onPressed: () async {
              if (trust && plan.hostId != null) await BuildService.instance.setTrust(plan.hostId!, Trust.trusted);
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: Text(tr('Upload and build', 'Envoyer et compiler')),
          ),
        ],
      ),
    ),
  );
}
