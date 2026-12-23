import 'package:flutter/material.dart';

import '../l10n.dart';
import '../mobsec/ai_tutor/credential_store.dart';
import '../mobsec/ai_tutor/models.dart';
import '../mobsec/ai_tutor/settings_store.dart';
import 'theme/ide_theme.dart';

class AiTutorSettingsScreen extends StatefulWidget {
  const AiTutorSettingsScreen({super.key});

  @override
  State<AiTutorSettingsScreen> createState() => _AiTutorSettingsScreenState();
}

class _AiTutorSettingsScreenState extends State<AiTutorSettingsScreen> {
  final store = AiTutorSettingsStore.instance;
  final credentials = const SecureAiCredentialStore();
  final endpoint = TextEditingController();
  final model = TextEditingController();
  final apiKey = TextEditingController();
  bool hasKey = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await store.load();
    var storageOk = true;
    String? key;
    try {
      key = await credentials.read();
    } catch (_) {
      storageOk = false;
    }
    if (!mounted) return;
    endpoint.text = store.value.endpoint;
    model.text = store.value.model;
    hasKey = key != null && key.trim().isNotEmpty;
    setState(() {});
    if (!storageOk) {
      _message(
        tr(
          'Secure storage is unavailable; the saved key could not be checked.',
          'Le stockage sécurisé est indisponible ; la clé enregistrée n\'a pas pu être vérifiée.',
        ),
      );
    }
  }

  @override
  void dispose() {
    endpoint.dispose();
    model.dispose();
    apiKey.dispose();
    super.dispose();
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _save() async {
    final s = store.value;
    final endpointText = endpoint.text.trim();
    final uri = endpointText.isEmpty ? null : AiTutorSettings.endpointUri(endpointText);
    if (endpointText.isNotEmpty && uri == null) {
      _message(
        tr(
          'Use an https:// endpoint with no query or fragment.',
          'Utilise une adresse https:// sans requête ni fragment.',
        ),
      );
      return;
    }
    if (s.enabled && s.mode == AiTutorMode.byok) {
      if (model.text.trim().isEmpty) {
        _message(
          tr(
            'Enter the model id before enabling BYOK mode.',
            'Saisis l\'identifiant du modèle avant d\'activer le mode BYOK.',
          ),
        );
        return;
      }
      if (!hasKey && apiKey.text.trim().isEmpty) {
        _message(
          tr('Save an API key before enabling BYOK mode.', 'Enregistre une clé API avant d\'activer le mode BYOK.'),
        );
        return;
      }
      if (uri == null) {
        _message(tr('Enter a valid BYOK endpoint.', 'Saisis un point d\'accès BYOK valide.'));
        return;
      }
    }
    final keyChanged = apiKey.text.trim().isNotEmpty;
    if (keyChanged) {
      try {
        await credentials.write(apiKey.text);
      } catch (_) {
        _message(
          tr(
            'Secure storage is unavailable; the API key was not saved.',
            'Le stockage sécurisé est indisponible ; la clé API n\'a pas été enregistrée.',
          ),
        );
        return;
      }
      apiKey.clear();
      hasKey = true;
    }
    await store.update(
      (x) => x.copyWith(
        endpoint: uri?.toString() ?? (endpointText.isEmpty ? x.endpoint : endpointText),
        model: model.text.trim(),
      ),
    );
    if (keyChanged) await store.update((x) => x.copyWith(consentFingerprint: ''));
    _message(tr('AI tutor settings saved.', 'Paramètres du tuteur IA enregistrés.'));
  }

  Future<void> _deleteKey() async {
    try {
      await credentials.delete();
    } catch (_) {
      _message(
        tr(
          'Secure storage is unavailable; the API key was not deleted.',
          'Le stockage sécurisé est indisponible ; la clé API n\'a pas été supprimée.',
        ),
      );
      return;
    }
    setState(() => hasKey = false);
    await store.update((s) => s.copyWith(consentFingerprint: ''));
  }

  String _modeLabel(AiTutorMode mode) => switch (mode) {
    AiTutorMode.automatic => tr('Automatic', 'Automatique'),
    AiTutorMode.hosted => tr('Hosted', 'Hébergé'),
    AiTutorMode.byok => tr('BYOK', 'BYOK'),
    AiTutorMode.offline => tr('Offline', 'Hors ligne'),
  };

  String _modeDesc(AiTutorMode mode) => switch (mode) {
    AiTutorMode.automatic => tr(
      'Uses the MOBSEC hosted AI service when available and falls back to the local tutor when necessary.',
      'Utilise le service IA MOBSEC hébergé quand il est disponible et revient au tuteur local si nécessaire.',
    ),
    AiTutorMode.hosted => tr(
      'Uses the MOBSEC-hosted AI service. Requires internet connectivity and permission for online processing.',
      'Utilise le service IA hébergé MOBSEC. Nécessite Internet et l\'autorisation de traitement en ligne.',
    ),
    AiTutorMode.byok => tr(
      'Connects to a supported AI provider using your own API key.',
      'Se connecte à un fournisseur IA compatible avec ta propre clé API.',
    ),
    AiTutorMode.offline => tr(
      'Uses the local AI tutor. No external AI requests are made.',
      'Utilise le tuteur IA local. Aucune requête IA externe n\'est effectuée.',
    ),
  };

  String _hostedStatus(AiTutorSettings s) {
    if (s.hostedEndpoint.trim().isEmpty) {
      return tr('Not configured (no hosted gateway URL).', 'Non configuré (aucune URL de passerelle hébergée).');
    }
    final uri = AiTutorSettings.endpointUri(s.hostedEndpoint);
    if (uri == null)
      return tr('Configuration error (invalid hosted URL).', 'Erreur de configuration (URL hébergée invalide).');
    return tr(
      'Gateway URL configured. Model availability is checked only when you make an explicit online request.',
      'URL de passerelle configurée. La disponibilité du modèle est vérifiée seulement lors d\'une requête en ligne explicite.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('AI tutor', 'Tuteur IA'))),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final s = store.value;
          final showByok = s.mode == AiTutorMode.byok || s.mode == AiTutorMode.automatic;
          final active = s.activeProvider;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                tr(
                  'The offline coach stays the default. Online AI is used only for an explicit request. Protected lab/challenge data never leaves this device.',
                  'Le coach hors ligne reste la norme. L\'IA en ligne est utilisée seulement sur demande explicite. Les données protégées de lab/défi ne quittent jamais cet appareil.',
                ),
                style: const TextStyle(color: Ide.textMuted),
              ),
              const SizedBox(height: 16),
              Text(tr('Mode', 'Mode'), style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              for (final mode in AiTutorMode.values)
                ListTile(
                  leading: Icon(
                    s.mode == mode ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                    color: s.mode == mode ? Ide.accent : Ide.textMuted,
                  ),
                  title: Text(_modeLabel(mode)),
                  subtitle: Text(_modeDesc(mode)),
                  onTap: () => store.update(
                    (x) => x.copyWith(mode: mode, enabled: mode != AiTutorMode.offline, consentFingerprint: ''),
                  ),
                ),
              SwitchListTile(
                title: Text(tr('Enable online AI tutor', 'Activer le tuteur IA en ligne')),
                subtitle: Text(tr('Off uses local tutor only.', 'Désactivé = tuteur local uniquement.')),
                value: s.enabled && s.mode != AiTutorMode.offline,
                onChanged: (v) => store.update(
                  (x) => x.copyWith(
                    enabled: v,
                    mode: v ? (x.mode == AiTutorMode.offline ? AiTutorMode.automatic : x.mode) : AiTutorMode.offline,
                    consentFingerprint: '',
                  ),
                ),
              ),
              if (s.mode == AiTutorMode.hosted || s.mode == AiTutorMode.automatic)
                Card(
                  color: Ide.panel,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      '${tr('Hosted status', 'Statut hébergé')}: ${_hostedStatus(s)}',
                      style: const TextStyle(color: Ide.textMuted),
                    ),
                  ),
                ),
              if (showByok) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: endpoint,
                  decoration: InputDecoration(
                    labelText: tr('BYOK endpoint (https)', 'Point d\'accès BYOK (https)'),
                    hintText: AiTutorSettings.defaultEndpoint,
                    border: const OutlineInputBorder(),
                  ),
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: TextInputType.url,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: model,
                  decoration: InputDecoration(
                    labelText: tr('BYOK model id', 'Identifiant modèle BYOK'),
                    border: const OutlineInputBorder(),
                  ),
                  autocorrect: false,
                  enableSuggestions: false,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: apiKey,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: hasKey ? tr('Replace API key', 'Remplacer la clé API') : tr('API key', 'Clé API'),
                    helperText: hasKey
                        ? tr(
                            'A key is saved on this device. Leave blank to keep it.',
                            'Une clé est enregistrée sur cet appareil. Laisse vide pour la garder.',
                          )
                        : tr(
                            'Stored securely on this device, never displayed again.',
                            'Enregistrée de façon sécurisée sur cet appareil, jamais réaffichée.',
                          ),
                    border: const OutlineInputBorder(),
                  ),
                  autocorrect: false,
                  enableSuggestions: false,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    FilledButton(onPressed: _save, child: Text(tr('Save BYOK settings', 'Enregistrer BYOK'))),
                    const SizedBox(width: 12),
                    if (hasKey)
                      TextButton.icon(
                        onPressed: _deleteKey,
                        icon: const Icon(Icons.delete_outline),
                        label: Text(tr('Delete key', 'Supprimer la clé')),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              SwitchListTile(
                title: Text(tr('Allow pasted text', 'Autoriser le texte collé')),
                subtitle: Text(
                  tr(
                    'Off by default. Pasted logs are shortened and redacted.',
                    'Désactivé par défaut. Les journaux collés sont raccourcis et masqués.',
                  ),
                ),
                value: s.includePasted,
                onChanged: (v) => store.update((x) => x.copyWith(includePasted: v)),
              ),
              const SizedBox(height: 12),
              Card(
                color: Ide.panel,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    tr(
                      'When online AI is set up and allowed, it is your main coach: each question goes to it first and the local coach answers if it fails. While a lab is unsolved, the local coach answers alone. Before the first request, and after changing mode/endpoint/model/key, MOBSEC asks for consent again. No redirects are followed. MOBSEC sends only the question and a few lesson excerpts: never flags, checker state, lab secrets, project files, global variables, saved logs or credentials. Hosted uses the MOBSEC gateway when configured; BYOK uses your key only in the Authorization header to your configured provider.',
                      'Quand l\'IA en ligne est configurée et autorisée, c\'est ton coach principal : chaque question lui est envoyée d\'abord et le coach local répond si elle échoue. Tant qu\'un lab n\'est pas résolu, le coach local répond seul. Avant la première requête, puis après un changement de mode/point d\'accès/modèle/clé, MOBSEC redemande ton accord. Aucune redirection n\'est suivie. MOBSEC envoie seulement la question et quelques extraits de leçons : jamais de drapeaux, d\'état du vérificateur, secrets de lab, fichiers du projet, variables globales, journaux enregistrés ou identifiants. Hébergé utilise la passerelle MOBSEC quand elle est configurée ; BYOK utilise ta clé seulement dans l\'en-tête Authorization vers ton fournisseur configuré.',
                    ),
                    style: const TextStyle(color: Ide.textMuted),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                s.mode == AiTutorMode.offline || !s.enabled
                    ? tr('Offline mode: no external AI requests.', 'Mode hors ligne : aucune requête IA externe.')
                    : active == AiTutorProviderKind.none
                    ? tr(
                        'Online mode selected but not configured; local tutor remains available.',
                        'Mode en ligne sélectionné mais non configuré ; le tuteur local reste disponible.',
                      )
                    : !s.consented
                    ? tr(
                        'Consent required before the first online request.',
                        'Consentement requis avant la première requête en ligne.',
                      )
                    : tr(
                        'Ready for explicit online requests (${active.name}).',
                        'Prêt pour des requêtes en ligne explicites (${active.name}).',
                      ),
                style: TextStyle(
                  color:
                      (s.enabled && s.mode != AiTutorMode.offline && active != AiTutorProviderKind.none && s.consented)
                      ? Ide.success
                      : Ide.warning,
                ),
              ),
              if (s.consented)
                TextButton(
                  onPressed: () => store.update((x) => x.copyWith(consentFingerprint: '')),
                  child: Text(tr('Revoke online consent', 'Révoquer le consentement en ligne')),
                ),
            ],
          );
        },
      ),
    );
  }
}
