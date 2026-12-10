import 'package:flutter/material.dart';
import '../models/survey_models.dart';
import '../theme/app_colors.dart';

class ProjectsBottomBar extends StatelessWidget {
  const ProjectsBottomBar({
    super.key,
    required this.projectTitle,
    required this.projectStatus,
    required this.savedProjectsCount,
    required this.onFinishProject,
    required this.onNewProject,
    required this.onEditOrOpenProjects,
    required this.onDeleteCurrentProject,
  });

  final String projectTitle;
  final ProjectStatus projectStatus;
  final int savedProjectsCount;
  final VoidCallback onFinishProject;
  final VoidCallback onNewProject;
  final VoidCallback onEditOrOpenProjects;
  final VoidCallback onDeleteCurrentProject;

  Future<void> _confirmDelete(BuildContext context) async {
    final name = projectTitle.trim().isEmpty ? 'Senza nome' : projectTitle.trim();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminare questo progetto?'),
        content: Text(
          'Il progetto "$name", le sue planimetrie e tutti i suoi punti verranno eliminati definitivamente.',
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
            child: const Text('Sì, elimina'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      onDeleteCurrentProject();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isClosed = projectStatus == ProjectStatus.closed;
    final displayTitle =
        projectTitle.trim().isEmpty ? 'Progetto corrente' : projectTitle.trim();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'GESTIONE PROGETTO ($savedProjectsCount in memoria)',
                        style: theme.textTheme.labelLarge,
                      ),
                      const SizedBox(height: 2),
                      Text.rich(
                        TextSpan(
                          text: '$displayTitle · ',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          children: [
                            TextSpan(
                              text: isClosed ? 'Chiuso' : 'Attivo',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isClosed
                                    ? AppColors.crosshairRed
                                    : AppColors.excelGreen,
                              ),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: onEditOrOpenProjects,
                  icon: Icon(
                    Icons.folder_open,
                    size: 16,
                    color: scheme.primary,
                  ),
                  label: Text(
                    'Archivio ($savedProjectsCount)',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: FilledButton.icon(
                      onPressed: isClosed ? null : onFinishProject,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.excelGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      icon: const Icon(Icons.check_circle_outline, size: 16),
                      label: Text(
                        isClosed ? 'Chiuso' : 'Fine progetto',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: FilledButton.icon(
                      onPressed: onNewProject,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      icon: const Icon(Icons.add_circle_outline, size: 16),
                      label: const Text(
                        'Nuovo progetto',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: OutlinedButton.icon(
                      onPressed: onEditOrOpenProjects,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 16,
                        color: scheme.primary,
                      ),
                      label: const Text(
                        'Modifica',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: OutlinedButton.icon(
                      onPressed: () => _confirmDelete(context),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(
                          color: AppColors.crosshairRed,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      icon: const Icon(
                        Icons.delete_outline,
                        size: 16,
                        color: AppColors.crosshairRed,
                      ),
                      label: const Text(
                        'Elimina',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.crosshairRed,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
