import 'package:flutter/material.dart';
import '../models/survey_models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

const String kAppVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '1.0.0',
);
const String kBuildNumber = String.fromEnvironment(
  'BUILD_NUMBER',
  defaultValue: '1',
);

class AccountSettingsView extends StatelessWidget {
  const AccountSettingsView({
    super.key,
    required this.userId,
    required this.userEmail,
    required this.userDisplayName,
    required this.userPhotoUrl,
    required this.isAuthBusy,
    required this.cloudProjectId,
    required this.themePreference,
    required this.savedProjectsCount,
    required this.onSignInGoogle,
    required this.onSignOut,
    required this.onThemePreferenceChanged,
    required this.onOpenProjectsManager,
  });

  final String? userId;
  final String? userEmail;
  final String? userDisplayName;
  final String? userPhotoUrl;
  final bool isAuthBusy;
  final String? cloudProjectId;
  final ThemePreference themePreference;
  final int savedProjectsCount;
  final VoidCallback onSignInGoogle;
  final VoidCallback onSignOut;
  final ValueChanged<ThemePreference> onThemePreferenceChanged;
  final VoidCallback onOpenProjectsManager;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final signedIn = userId != null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'ACCOUNT E SINCRONIZZAZIONE CLOUD',
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: 12),
                if (signedIn) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.excelGreen.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.excelGreen.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundColor: AppColors.excelGreen,
                          backgroundImage:
                              (userPhotoUrl != null && userPhotoUrl!.isNotEmpty)
                                  ? NetworkImage(userPhotoUrl!)
                                  : null,
                          child: (userPhotoUrl == null || userPhotoUrl!.isEmpty)
                              ? Text(
                                  (userDisplayName ?? userEmail ?? 'U')
                                      .trim()
                                      .substring(0, 1)
                                      .toUpperCase(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                userDisplayName?.trim().isNotEmpty == true
                                    ? userDisplayName!
                                    : (userEmail ?? 'Account Google'),
                                style: theme.textTheme.titleSmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (userEmail != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  userEmail!,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                              const SizedBox(height: 4),
                              const Text(
                                'Progetti e punti sincronizzati su cloud',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.excelGreen,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.cloud_done_rounded,
                          color: AppColors.excelGreen,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 46,
                    child: OutlinedButton.icon(
                      onPressed: onSignOut,
                      icon: const Icon(Icons.logout, size: 18),
                      label: const Text(
                        'Disconnetti Account Google',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ] else ...[
                  Text(
                    'Accedi con il tuo account Google per salvare cantieri, stazioni, coordinate e punti nel cloud Firestore e ritrovarli su tutti i dispositivi.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: isAuthBusy ? null : onSignInGoogle,
                      icon: isAuthBusy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.login_rounded, size: 20),
                      label: Text(
                        isAuthBusy ? 'Accesso in corso...' : 'Accedi con Google',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
                if (cloudProjectId != null && cloudProjectId!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Cloud ID: $cloudProjectId',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontFamily: AppTheme.fontMono,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'ASPETTO E TEMA',
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  'Automatico di default in base alle impostazioni del dispositivo (Chiaro / Scuro).',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                SegmentedButton<ThemePreference>(
                  segments: const [
                    ButtonSegment(
                      value: ThemePreference.system,
                      icon: Icon(Icons.brightness_auto_rounded, size: 18),
                      label: Text('Sistema'),
                    ),
                    ButtonSegment(
                      value: ThemePreference.light,
                      icon: Icon(Icons.light_mode_outlined, size: 18),
                      label: Text('Chiaro'),
                    ),
                    ButtonSegment(
                      value: ThemePreference.dark,
                      icon: Icon(Icons.dark_mode_outlined, size: 18),
                      label: Text('Scuro'),
                    ),
                  ],
                  selected: {themePreference},
                  onSelectionChanged: (selection) {
                    if (selection.isNotEmpty) {
                      onThemePreferenceChanged(selection.first);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: scheme.primaryContainer,
                  foregroundColor: scheme.primary,
                  child: const Icon(Icons.folder_copy_outlined),
                ),
                title: const Text(
                  'Archivio Cantieri',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text('$savedProjectsCount progetti salvati in locale'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: onOpenProjectsManager,
              ),
              const Divider(height: 1),
              ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset(
                    'assets/images/app_icon.jpg',
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                  ),
                ),
                title: const Text(
                  'Rilievo Nikon C-100 · Stazione Totale',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'filmec engineering · OCR HA/HD/VD · CAD DXF AC1009 · XLSX',
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  Icons.verified_outlined,
                  color: scheme.onSurfaceVariant,
                ),
                title: const Text(
                  'Versione applicazione',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                trailing: Text(
                  '$kAppVersion ($kBuildNumber)',
                  style: TextStyle(
                    fontFamily: AppTheme.fontMono,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
