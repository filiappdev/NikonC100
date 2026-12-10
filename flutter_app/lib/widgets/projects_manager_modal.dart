import 'package:flutter/material.dart';
import '../models/survey_models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

class ProjectsManagerModal extends StatefulWidget {
  const ProjectsManagerModal({
    super.key,
    required this.projects,
    required this.activeProjectId,
    required this.pointCountsByProject,
    required this.onSelectProject,
    required this.onCreateNewProject,
    required this.onDeleteProject,
  });

  final List<SurveyProject> projects;
  final String activeProjectId;
  final Map<String, int> pointCountsByProject;
  final void Function(String projectId, bool unlockIfClosed) onSelectProject;
  final VoidCallback onCreateNewProject;
  final ValueChanged<String> onDeleteProject;

  @override
  State<ProjectsManagerModal> createState() => _ProjectsManagerModalState();
}

class _ProjectsManagerModalState extends State<ProjectsManagerModal> {
  String? _confirmDeleteId;

  String _formatDate(String raw, int fallbackMillis) {
    if (raw.trim().isNotEmpty) return raw.replaceAll('T', ' ');
    final d = DateTime.fromMillisecondsSinceEpoch(fallbackMillis);
    String pad(int v) => v.toString().padLeft(2, '0');
    return '${pad(d.day)}/${pad(d.month)}/${d.year} ${pad(d.hour)}:${pad(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 620),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
              child: Row(
                children: [
                  Icon(Icons.folder_open, color: scheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Progetti salvati in memoria',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Riapri un rilievo precedente per consultarlo, esportarlo o modificarlo',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.all(14),
                itemCount: widget.projects.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (ctx, index) {
                  final proj = widget.projects[index];
                  final isCurrent = proj.id == widget.activeProjectId;
                  final ptsCount = widget.pointCountsByProject[proj.id] ?? 0;
                  final title = proj.projectTitle.trim().isEmpty
                      ? 'Progetto senza nome'
                      : proj.projectTitle.trim();
                  final isClosed = proj.status == ProjectStatus.closed;
                  final hasP1 = proj.plan1ImgPath != null;
                  final hasP2 = proj.plan2ImgPath != null;

                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isCurrent
                          ? scheme.surfaceContainerHighest
                          : scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isCurrent
                            ? scheme.primary
                            : scheme.outline.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          title,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (isCurrent) ...[
                                        const SizedBox(width: 6),
                                        Text(
                                          'Aperto ora',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: scheme.primary,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 2,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        _formatDate(
                                          proj.surveyDateTime,
                                          proj.createdAtMillis,
                                        ),
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          fontFamily: AppTheme.fontMono,
                                        ),
                                      ),
                                      const Text('·'),
                                      Text(
                                        '$ptsCount ${ptsCount == 1 ? 'punto' : 'punti'}',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          fontFamily: AppTheme.fontMono,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const Text('·'),
                                      Text(
                                        isClosed ? 'Chiuso' : 'Attivo',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: isClosed
                                              ? AppColors.crosshairRed
                                              : AppColors.excelGreen,
                                        ),
                                      ),
                                      if (hasP1 || hasP2) ...[
                                        const Text('·'),
                                        Text(
                                          [
                                            if (hasP1) 'Plan 1',
                                            if (hasP2) 'Plan 2',
                                          ].join(' + '),
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (_confirmDeleteId == proj.id)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TextButton(
                                    onPressed: () =>
                                        setState(() => _confirmDeleteId = null),
                                    child: const Text('Annulla'),
                                  ),
                                  FilledButton(
                                    onPressed: () {
                                      setState(() => _confirmDeleteId = null);
                                      widget.onDeleteProject(proj.id);
                                    },
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.crosshairRed,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10),
                                    ),
                                    child: const Text('Conferma'),
                                  ),
                                ],
                              )
                            else
                              IconButton(
                                onPressed: () =>
                                    setState(() => _confirmDeleteId = proj.id),
                                tooltip: 'Elimina $title',
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: AppColors.crosshairRed,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: () {
                                widget.onSelectProject(proj.id, false);
                                Navigator.of(context).pop();
                              },
                              child: Text(
                                isCurrent
                                    ? 'Visualizza corrente'
                                    : 'Apri progetto',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            if (isClosed)
                              FilledButton(
                                onPressed: () {
                                  widget.onSelectProject(proj.id, true);
                                  Navigator.of(context).pop();
                                },
                                child: const Text(
                                  'Riapri e modifica',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: SizedBox(
                height: 46,
                child: FilledButton.icon(
                  onPressed: () {
                    widget.onCreateNewProject();
                    Navigator.of(context).pop();
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.resedaGreen,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.add_circle_outline),
                  label: const Text(
                    'Crea Nuovo Progetto',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
