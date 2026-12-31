import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

Future<void> showUserManualModal(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => const _UserManualSheet(),
  );
}

class _UserManualSheet extends StatefulWidget {
  const _UserManualSheet();

  @override
  State<_UserManualSheet> createState() => _UserManualSheetState();
}

class _UserManualSheetState extends State<_UserManualSheet> {
  final ScrollController _scrollCtrl = ScrollController();
  final List<GlobalKey> _sectionKeys = List.generate(7, (_) => GlobalKey());

  static const List<String> _sectionLabels = [
    'Testata',
    'Cantiere',
    '1. Schermo',
    '2–4. Dati',
    '5. Mirino',
    'Tabella',
    'Export',
  ];

  int _selectedSection = 0;

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _jumpTo(int index) {
    setState(() => _selectedSection = index);
    final ctx = _sectionKeys[index].currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        alignment: 0.04,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final maxH = MediaQuery.sizeOf(context).height * 0.9;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH, maxWidth: 680),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 2, 12, 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.menu_book_rounded,
                    color: scheme.onPrimaryContainer,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Manuale Operativo',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Guida rapida ai tasti e alle funzioni Nikon C-100',
                        style: theme.textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                  tooltip: 'Chiudi',
                ),
              ],
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _sectionLabels.length,
              separatorBuilder: (_, i) => const SizedBox(width: 6),
              itemBuilder: (context, idx) {
                final selected = _selectedSection == idx;
                return ChoiceChip(
                  label: Text(
                    _sectionLabels[idx],
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: selected ? scheme.onPrimary : scheme.onSurface,
                    ),
                  ),
                  selected: selected,
                  showCheckmark: false,
                  selectedColor: scheme.primary,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => _jumpTo(idx),
                );
              },
            ),
          ),
          const Divider(height: 16),
          Expanded(
            child: SingleChildScrollView(
              controller: _scrollCtrl,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _LegendBanner(theme: theme, scheme: scheme),
                  const SizedBox(height: 12),
                  _ManualSection(
                    key: _sectionKeys[0],
                    icon: Icons.view_headline_rounded,
                    color: AppColors.nikonTopBar,
                    title: 'Testata Principale (Barra in alto)',
                    items: const [
                      _ManualItem(
                        icon: Icons.menu_book_outlined,
                        title: 'Manuale Operativo',
                        description:
                            'Apre questa guida rapida in qualsiasi momento durante il rilievo.',
                      ),
                      _ManualItem(
                        icon: Icons.dark_mode_outlined,
                        title: 'Tema Chiaro / Scuro',
                        description:
                            'Alterna rapidamente tra modalità chiara e scura (utile sotto il sole o al chiuso).',
                      ),
                      _ManualItem(
                        icon: Icons.folder_open_outlined,
                        title: 'Archivio Cantieri',
                        description:
                            'Mostra tutti i rilievi salvati con il numero totale sul badge. Puoi aprirne uno, crearne uno nuovo o eliminare quelli obsoleti.',
                      ),
                      _ManualItem(
                        icon: Icons.account_circle_outlined,
                        title: 'Accedi / Account Google',
                        description:
                            'Collega il tuo account Google per sincronizzare cantieri, punti e impostazioni sul cloud. Tocca l\'avatar per aprire Impostazioni o Disconnetti.',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _ManualSection(
                    key: _sectionKeys[1],
                    icon: Icons.apartment_rounded,
                    color: AppColors.resedaGreen,
                    title: 'Dati Cantiere, Stazioni e Planimetrie',
                    items: const [
                      _ManualItem(
                        icon: Icons.edit_note_rounded,
                        title: 'Titolo, Data/Ora e GPS',
                        description:
                            'Inserisci il nome del cantiere, seleziona o aggiorna la data e acquisisci le coordinate GPS di partenza con il tasto posizione.',
                      ),
                      _ManualItem(
                        icon: Icons.change_history_rounded,
                        title: 'Stazioni (Triangolo Rosso)',
                        description:
                            'Configura nome stazione, altezza strumento (HI) e quota terreno. Puoi aggiungere più stazioni e posizionare il triangolo rosso direttamente sulla planimetria.',
                      ),
                      _ManualItem(
                        icon: Icons.photo_library_outlined,
                        title: 'Sorgente Foto',
                        description:
                            'Scegli se caricare le foto dello schermo C-100 e delle planimetrie da Fotocamera o da Galleria.',
                      ),
                      _ManualItem(
                        icon: Icons.map_outlined,
                        title: 'Planimetrie (Plan 1, Plan 2…)',
                        description:
                            'Carica una o più planimetrie o schizzi (puoi aggiungere slot extra o rimuovere quelli non usati) su cui fissare stazioni e punti rilevati.',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _ManualSection(
                    key: _sectionKeys[2],
                    icon: Icons.center_focus_weak_rounded,
                    color: AppColors.distoOrange,
                    title: '1. Schermo Nikon C-100 (VD / HA / HD)',
                    items: const [
                      _ManualItem(
                        icon: Icons.flashlight_on_outlined,
                        title: 'Uso al buio: Flash / Torcia a 45° e Retroilluminazione',
                        description:
                            'Accendi la retroilluminazione sul Nikon C-100; se il dispositivo lo consente puoi attivare Torcia, Flash allo scatto o Auto (preferendo luce laterale a 45° per evitare riflessi sul vetro).',
                      ),
                      _ManualItem(
                        icon: Icons.lock_outline_rounded,
                        title: 'Blocco AE/AF sul Display ed EV (-0.6)',
                        description:
                            'Tocca il display nell\'anteprima per impostare messa a fuoco ed esposizione sul ROI. L\'app riduce l\'EV per non impastare le cifre retroilluminate e blocca AE/AF tra i frame.',
                      ),
                      _ManualItem(
                        icon: Icons.document_scanner_outlined,
                        title: 'Lettura rapida 5×7, CLAHE e 3 Frame OCR',
                        description:
                            'Inquadra il display nel riquadro arancione: lo scatto legge i segmenti 5×7 del C-100 con CLAHE, sogliatura adattiva (invertita al buio) e voto temporale fino a 3 frame.',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _ManualSection(
                    key: _sectionKeys[3],
                    icon: Icons.straighten_rounded,
                    color: AppColors.stationBlue,
                    title: '2–4. Campi Punto, Microfono e Planimetria',
                    items: const [
                      _ManualItem(
                        icon: Icons.swap_horiz_rounded,
                        title: '2. Misura da punto / 3. PUNTO RILEVATO',
                        description:
                            'Indica da quale stazione o punto precedente stai battendo e il codice/nome del nuovo punto rilevato. Il tasto di copia rapida riprende l\'ultimo punto.',
                      ),
                      _ManualItem(
                        icon: Icons.height_rounded,
                        title: 'Altezza Prisma (m) e 4. Note',
                        description:
                            'Inserisci l\'altezza prisma per il calcolo esatto della quota relativa e annota dettagli utili per il rilievo o il disegno CAD.',
                      ),
                      _ManualItem(
                        icon: Icons.mic_none_rounded,
                        title: 'Dettatura Vocale',
                        description:
                            'Tocca l\'icona microfono accanto ai campi per dettare il testo a voce (tocca di nuovo per fermare la dettatura).',
                      ),
                      _ManualItem(
                        icon: Icons.my_location_rounded,
                        title: 'Planimetria Punto (Target Blu)',
                        description:
                            'Scegli la planimetria (P1, P2…) e tocca "Segna su Plan" per posizionare il target blu sul punto esatto. La quota relativa calcolata viene associata automaticamente.',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _ManualSection(
                    key: _sectionKeys[4],
                    icon: Icons.gps_fixed_rounded,
                    color: AppColors.crosshairRed,
                    title: '5. Rif. PUNTO RILEVATO (Reticolo Modificabile)',
                    items: const [
                      _ManualItem(
                        icon: Icons.center_focus_weak_rounded,
                        title: 'Tasto Scatta / Cambia e Flash',
                        description:
                            'Apre sempre la fotocamera live con il reticolo rosso sovrapposto allo schermo; in alto e nell\'anteprima trovi i tasti per attivare Flash allo scatto, Torcia o Auto se il dispositivo lo consente (e l\'icona Galleria).',
                      ),
                      _ManualItem(
                        icon: Icons.touch_app_outlined,
                        title: 'Gesti sullo Schermo',
                        description:
                            'Tocca o trascina con 1 dito per spostare il centro del reticolo (X/Y). Usa 2 dita (pizzica e ruota) per cambiare Scala e Angolo in tempo reale.',
                      ),
                      _ManualItem(
                        icon: Icons.tune_rounded,
                        title: 'Cursori Live (X, Y, Scala, Angolo)',
                        description:
                            'Sotto l\'anteprima trovi i 4 cursori di precisione (X/Y 5%–95%, Scala 0.5x–2.5x, Angolo -45°/+45°). Usa il tasto Controlli per nasconderli o mostrarli mentre inquadri.',
                      ),
                      _ManualItem(
                        icon: Icons.center_focus_strong,
                        title: 'Centra e Conferma Foto',
                        description:
                            'Il tasto Centra riporta il mirino al centro. Dopo lo scatto si apre la schermata di conferma: puoi rifinire il reticolo e toccare "Conferma e Salva Foto" per imprimerlo nella foto.',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _ManualSection(
                    key: _sectionKeys[5],
                    icon: Icons.table_chart_outlined,
                    color: AppColors.cadIndigo,
                    title: 'Anteprima, Tabella Punti e Planimetrie',
                    items: const [
                      _ManualItem(
                        icon: Icons.scatter_plot_outlined,
                        title: 'Scheda Anteprima (2ª scheda in basso)',
                        description:
                            'Disegna dal vivo stazioni e tutti i punti rilevati in Planimetria X-Y e Profilo Z, ancorando la Stazione 1 a X=0, Y=0 e Z=H strumento. Puoi fare zoom/pan e toccare un punto per leggerne X, Y e Z.',
                      ),
                      _ManualItem(
                        icon: Icons.add_task_rounded,
                        title: 'Aggiungi punto a tabella',
                        description:
                            'Salva il punto corrente con misure, quota relativa calcolata, note, foto schermo, foto mirino e pin su planimetria.',
                      ),
                      _ManualItem(
                        icon: Icons.edit_outlined,
                        title: 'Modifica, Riposiziona o Elimina',
                        description:
                            'Ogni riga nella scheda Tabella mostra le miniature delle foto, la quota calcolata e i tasti rapidi per modificare i valori, spostare il simbolo blu sulla planimetria o eliminare il punto.',
                      ),
                      _ManualItem(
                        icon: Icons.layers_outlined,
                        title: 'Anteprima Planimetrie Annotate',
                        description:
                            'Visualizza tutte le planimetrie caricate con stazioni (triangolo rosso) e punti rilevati (target blu) aggiornati in tempo reale.',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _ManualSection(
                    key: _sectionKeys[6],
                    icon: Icons.file_download_outlined,
                    color: AppColors.excelGreen,
                    title: 'Esportazione, Gestione Cantieri e Impostazioni',
                    items: const [
                      _ManualItem(
                        icon: Icons.table_view_rounded,
                        title: 'Excel .xlsx / CAD .dxf / CSV',
                        description:
                            'Genera subito il foglio Excel formattato, il disegno CAD DXF con stazioni e punti in coordinate locali oppure il file CSV.',
                      ),
                      _ManualItem(
                        icon: Icons.folder_zip_outlined,
                        title: 'ZIP + Tutto',
                        description:
                            'Crea un archivio unico contenente tabelle, DXF, file JSON, planimetrie annotate e tutte le foto con mirino impresso.',
                      ),
                      _ManualItem(
                        icon: Icons.lock_outline_rounded,
                        title: 'Barra Cantieri in basso',
                        description:
                            'Permette di chiudere/bloccare il rilievo terminato (riapribile in seguito), aprire l\'archivio, creare un nuovo cantiere o eliminare quello corrente.',
                      ),
                      _ManualItem(
                        icon: Icons.settings_outlined,
                        title: 'Scheda Impostazioni',
                        description:
                            'Gestisce la preferenza tema (Sistema, Chiaro, Scuro), lo stato dell\'account Google/Cloud e la versione/build progressiva dell\'app.',
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text(
                      'Ho capito, torna al rilievo',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendBanner extends StatelessWidget {
  const _LegendBanner({
    required this.theme,
    required this.scheme,
  });

  final ThemeData theme;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Legenda rapida simboli',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          const Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _LegendChip(
                color: AppColors.crosshairRed,
                icon: Icons.change_history_rounded,
                label: 'Stazione (Triangolo rosso)',
              ),
              _LegendChip(
                color: AppColors.stationBlue,
                icon: Icons.my_location_rounded,
                label: 'Punto (Target blu)',
              ),
              _LegendChip(
                color: AppColors.distoOrange,
                icon: Icons.gps_fixed_rounded,
                label: 'Reticolo foto collimata',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendChip extends StatelessWidget {
  const _LegendChip({
    required this.color,
    required this.icon,
    required this.label,
  });

  final Color color;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _ManualSection extends StatelessWidget {
  const _ManualSection({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.items,
  });

  final IconData icon;
  final Color color;
  final String title;
  final List<_ManualItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: isDark ? 0.24 : 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: color, size: 19),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 14,
                  color: scheme.outlineVariant.withValues(alpha: 0.55),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      items[i].icon,
                      size: 17,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          items[i].title,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            fontFamily: AppTheme.fontSans,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          items[i].description,
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ManualItem {
  const _ManualItem({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;
}
