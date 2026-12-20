import 'package:flutter/material.dart';
import '../models/survey_models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

class ProjectsManagerModal extends StatelessWidget {
  const ProjectsManagerModal({
    super.key,
    required this.projects,
    required this.activeProjectId,
    required this.pointCountsByProject,
    required this.onSelectProject,
    required this.onDeleteProject,
    required this.onCreateNewProject,
  });

  final List<SurveyProject> projects;
  final String activeProjectId;
  final Map<String, int> pointCountsByProject;
  final void Function(String projectId, bool unlockIfClosed) onSelectProject;
  final ValueChanged<String> onDeleteProject;
  final VoidCallback onCreateNewProject;

  String _formatDateLabel(String raw, int fallbackMillis) {
    if (raw.trim().isNotEmpty) {
      return raw.replaceAll('T', ' ');
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(fallbackMillis);
    String pad(int v) => v.toString().padLeft(2, '0');
    return '${dt.year}-${pad(dt.month)}-${pad(dt.day)} ${pad(dt.hour)}:${pad(dt.minute)}';
  }

  Future<void> _confirmDelete(
    BuildContext context,
    SurveyProject project,
  ) async {
    final name = project.projectTitle.trim().isEmpty
        ? 'Senza nome'
        : project.projectTitle.trim();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminare il cantiere?'),
        content: Text(
          'Verranno rimossi "$name", le relative planimetrie e tutti i suoi punti.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.crosshairRed,
              foregroundColor: Colors.white,
            ),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      onDeleteProject(project.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 16, 12),
            child: Row(
              children: [
                Icon(Icons.folder_special_outlined, color: scheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Archivio Cantieri',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${projects.length} rilievi salvati · riapri, modifica o elimina',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    onCreateNewProject();
                  },
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Nuovo'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: projects.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(28),
                    child: Text(
                      'Nessun progetto salvato.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    itemCount: projects.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, idx) {
                      final proj = projects[idx];
                      final isActive = proj.id == activeProjectId;
                      final isClosed = proj.status == ProjectStatus.closed;
                      final ptsCount = pointCountsByProject[proj.id] ?? 0;
                      final title = proj.projectTitle.trim().isEmpty
                          ? 'Cantiere senza nome'
                          : proj.projectTitle.trim();

                      return Material(
                        color: isActive
                            ? scheme.primaryContainer.withValues(alpha: 0.38)
                            : scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(18),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      title,
                                      style:
                                          theme.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    [
                                      if (isActive) 'In uso',
                                      isClosed ? 'Chiuso' : 'Attivo',
                                    ].join(' · '),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: isClosed
                                          ? AppColors.crosshairRed
                                          : (isActive
                                              ? scheme.primary
                                              : AppColors.excelGreen),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${_formatDateLabel(proj.surveyDateTime, proj.updatedAtMillis)} · ${proj.stations.length} stazioni · $ptsCount punti',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontFamily: AppTheme.fontMono,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              if (proj.startCoordinates.trim().isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  'GPS: ${proj.startCoordinates}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 11,
                                    fontFamily: AppTheme.fontMono,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: isActive
                                        ? FilledButton.tonalIcon(
                                            onPressed: () {
                                              onSelectProject(proj.id, true);
                                              Navigator.of(context).pop();
                                            },
                                            icon: Icon(
                                              isClosed
                                                  ? Icons.lock_open_rounded
                                                  : Icons.check_circle_outline,
                                              size: 16,
                                            ),
                                            label: Text(
                                              isClosed
                                                  ? 'Riapri e modifica'
                                                  : 'Progetto aperto',
                                            ),
                                          )
                                        : FilledButton.icon(
                                            onPressed: () {
                                              onSelectProject(proj.id, true);
                                              Navigator.of(context).pop();
                                            },
                                            icon: Icon(
                                              isClosed
                                                  ? Icons.lock_open_rounded
                                                  : Icons.edit_outlined,
                                              size: 16,
                                            ),
                                            label: Text(
                                              isClosed
                                                  ? 'Riapri e modifica'
                                                  : 'Apri',
                                            ),
                                          ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    onPressed: () =>
                                        _confirmDelete(context, proj),
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: AppColors.crosshairRed,
                                    ),
                                    tooltip: 'Elimina progetto',
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
