import 'package:flutter/material.dart';
import '../models/survey_models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

class AccountSettingsView extends StatelessWidget {
  const AccountSettingsView({
    super.key,
    required this.userId,
    required this.userEmail,
    required this.userDisplayName,
    required this.userPhotoUrl,
    required this.cloudProjectId,
    required this.isAuthBusy,
    required this.isDarkTheme,
    required this.distoModel,
    required this.photoSource,
    required this.pointsCount,
    this.isModal = false,
    required this.onSignIn,
    required this.onSignOut,
    required this.onToggleTheme,
    required this.onDistoModelChanged,
    required this.onPhotoSourceChanged,
    this.onClose,
  });

  static const String appVersion = '1.0.0';
  static const String appBuildNumber = '1';

  final String? userId;
  final String? userEmail;
  final String? userDisplayName;
  final String? userPhotoUrl;
  final String? cloudProjectId;
  final bool isAuthBusy;
  final bool isDarkTheme;
  final DistoModel distoModel;
  final PhotoSource photoSource;
  final int pointsCount;
  final bool isModal;
  final VoidCallback onSignIn;
  final VoidCallback onSignOut;
  final VoidCallback onToggleTheme;
  final ValueChanged<DistoModel> onDistoModelChanged;
  final ValueChanged<PhotoSource> onPhotoSourceChanged;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isSignedIn = userEmail != null && userEmail!.isNotEmpty;
    final displayName = (userDisplayName?.trim().isNotEmpty == true)
        ? userDisplayName!.trim()
        : (userEmail?.split('@').first ?? 'Utente Google');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Impostazioni e Account',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Account Google, preferenze strumento e versione app',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isModal && onClose != null)
                  IconButton(
                    onPressed: onClose,
                    tooltip: 'Chiudi impostazioni',
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
            const Divider(height: 24),
            Row(
              children: [
                Icon(Icons.person_outline, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Text(
                  'Account Google e Cloud',
                  style: theme.textTheme.labelLarge,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: scheme.outline.withValues(alpha: 0.4)),
              ),
              child: isSignedIn
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 22,
                              backgroundColor: AppColors.distoOrange,
                              backgroundImage: (userPhotoUrl != null &&
                                      userPhotoUrl!.isNotEmpty)
                                  ? NetworkImage(userPhotoUrl!)
                                  : null,
                              child: (userPhotoUrl == null ||
                                      userPhotoUrl!.isEmpty)
                                  ? const Icon(Icons.person, color: Colors.white)
                                  : null,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    displayName,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    userEmail!,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 4),
                                  const Row(
                                    children: [
                                      Icon(
                                        Icons.check_circle_outline,
                                        size: 14,
                                        color: Color(0xFF1D6F42),
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'Sincronizzazione Google Cloud attiva',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF1D6F42),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (userId != null && userId!.isNotEmpty) ...[
                          const Divider(height: 20),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'ID account',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              Flexible(
                                child: Text(
                                  userId!,
                                  style: const TextStyle(
                                    fontFamily: AppTheme.fontMono,
                                    fontSize: 11,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 10),
                        Text(
                          'I punti tabella e le preferenze del cantiere sono sincronizzati sul cloud Firebase; le foto acquisite restano sul dispositivo.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: isAuthBusy ? null : onSignIn,
                                icon: const Icon(Icons.switch_account_outlined,
                                    size: 18),
                                label: const Text('Cambia account'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: onSignOut,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.crosshairRed,
                                  side: BorderSide(
                                    color: AppColors.crosshairRed
                                        .withValues(alpha: 0.45),
                                  ),
                                ),
                                icon: const Icon(Icons.logout, size: 18),
                                label: const Text('Disconnetti'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.cloud_off_outlined,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Modalità solo locale',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Accedi con Google per sincronizzare automaticamente rilievi e impostazioni tra i tuoi dispositivi.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 46,
                          child: FilledButton.icon(
                            onPressed: isAuthBusy ? null : onSignIn,
                            icon: isAuthBusy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.login),
                            label: Text(
                              isAuthBusy
                                  ? 'Accesso in corso...'
                                  : 'Accedi con Google',
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
            const Divider(height: 28),
            Row(
              children: [
                Icon(Icons.tune, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Text(
                  'Preferenze applicazione',
                  style: theme.textTheme.labelLarge,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Tema aspetto', style: theme.textTheme.bodyMedium),
                OutlinedButton.icon(
                  onPressed: onToggleTheme,
                  icon: Icon(
                    isDarkTheme ? Icons.dark_mode : Icons.light_mode,
                    size: 18,
                  ),
                  label: Text(isDarkTheme ? 'Scuro' : 'Chiaro'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Strumento DISTO', style: theme.textTheme.bodyMedium),
                SegmentedButton<DistoModel>(
                  segments: const [
                    ButtonSegment(
                      value: DistoModel.classic,
                      label: Text('Classic'),
                    ),
                    ButtonSegment(
                      value: DistoModel.d5,
                      label: Text('D5'),
                    ),
                  ],
                  selected: {distoModel},
                  onSelectionChanged: (set) {
                    if (set.isNotEmpty) onDistoModelChanged(set.first);
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Sorgente foto', style: theme.textTheme.bodyMedium),
                SegmentedButton<PhotoSource>(
                  segments: const [
                    ButtonSegment(
                      value: PhotoSource.camera,
                      label: Text('Fotocamera'),
                    ),
                    ButtonSegment(
                      value: PhotoSource.gallery,
                      label: Text('Galleria'),
                    ),
                  ],
                  selected: {photoSource},
                  onSelectionChanged: (set) {
                    if (set.isNotEmpty) onPhotoSourceChanged(set.first);
                  },
                ),
              ],
            ),
            const Divider(height: 28),
            Row(
              children: [
                Icon(Icons.info_outline, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Text(
                  'Versione applicazione',
                  style: theme.textTheme.labelLarge,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: scheme.outline.withValues(alpha: 0.4)),
              ),
              child: Column(
                children: [
                  _InfoRow(label: 'Applicazione', value: 'Rilievo Disto'),
                  const Divider(height: 1),
                  _InfoRow(
                    label: 'Versione',
                    value: 'v$appVersion (Build $appBuildNumber)',
                    isHighlighted: true,
                    isMono: true,
                  ),
                  const Divider(height: 1),
                  _InfoRow(label: 'Piattaforma', value: 'Android / Flutter'),
                  const Divider(height: 1),
                  _InfoRow(
                    label: 'Progetto cloud',
                    value: (cloudProjectId != null && cloudProjectId!.isNotEmpty)
                        ? cloudProjectId!
                        : 'Solo locale',
                    isMono: true,
                  ),
                  const Divider(height: 1),
                  _InfoRow(
                    label: 'Punti nel rilievo',
                    value: '$pointsCount',
                    isMono: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.isHighlighted = false,
    this.isMono = false,
  });

  final String label;
  final String value;
  final bool isHighlighted;
  final bool isMono;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: isMono ? AppTheme.fontMono : null,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isHighlighted ? scheme.primary : scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
