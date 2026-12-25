import 'dart:convert';
import 'package:flutter/material.dart' hide Page;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:share_plus/share_plus.dart';
import '../core/api.dart' as api;
import '../shared/busy.dart';
import '../shared/diagram_viewer.dart';
import '../shared/download_file.dart';
import '../shared/widgets.dart';
import 'report.dart';

class ToolsScreen extends StatefulWidget {
  const ToolsScreen({super.key, required this.projectId});
  final int projectId;
  @override
  State<ToolsScreen> createState() => _ToolsState();
}

class _ToolsState extends State<ToolsScreen> with Busy {
  final question = TextEditingController(), request = TextEditingController();
  final generationInstructions = TextEditingController();
  final generationTitle = TextEditingController();
  String answer = '', mermaid = '', assistantSuggestion = '';
  String diagramSvg = '', diagramDrawio = '';
  Map<String, dynamic>? diagramGraph;
  String generatedChapter = '';
  String generatedTitle = '';
  int writtenCount = 0;
  int totalCount = 0;
  List sources = [];
  List chapters = [];
  int? draftChapterId;
  String get base => '/projects/${widget.projectId}';

  @override
  void initState() {
    super.initState();
    run(loadChapters);
  }

  Future<void> loadChapters() async {
    chapters = await api.get('$base/chapters') as List;
    final report = await api.get('$base/report') as Map;
    writtenCount = (report['written_count'] as int?) ?? 0;
    totalCount = (report['total_count'] as int?) ?? chapters.length;
  }

  @override
  void dispose() {
    question.dispose();
    request.dispose();
    generationInstructions.dispose();
    generationTitle.dispose();
    super.dispose();
  }

  Future<void> generateChapter() async {
    final title = generationTitle.text.trim();
    final prompt = generationInstructions.text.trim();
    if (title.length < 3) throw 'Saisis le titre du chapitre.';
    if (prompt.length < 10) throw 'Ajoute des consignes de rédaction plus précises.';

    if (draftChapterId == null) {
      for (final chapter in chapters) {
        if ((chapter['title'] as String).trim().toLowerCase() == title.toLowerCase()) {
          draftChapterId = chapter['id'] as int;
          break;
        }
      }
      if (draftChapterId == null) {
        final created = await api.post('$base/chapters', {'title': title});
        draftChapterId = created['id'] as int;
        await loadChapters();
      }
    }

    final result = await api.post('/chapters/$draftChapterId/generate', {'instructions': prompt});
    generatedChapter = result['content'] ?? '';
    generatedTitle = title;
    await loadChapters();
    if (mounted) {
      toast(context, 'Chapitre ajouté au rapport complet ($writtenCount / $totalCount rédigés).');
    }
  }

  Future<void> ask() async {
    final r = await api.post('$base/assistant', {'question': question.text.trim()});
    answer = r['answer'];
    sources = r['sources'];
    assistantSuggestion = r['suggestion']?['action'] ?? '';
  }

  Future<void> generatePlan() async {
    await api.post('$base/plan');
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> openReport() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => FullReportScreen(projectId: widget.projectId)),
    );
    if (mounted) run(loadChapters);
  }

  Future<void> draw() async {
    if (request.text.trim().length < 3) throw 'Décris le diagramme à générer.';
    final r = await api.post('$base/diagram', {'request': request.text.trim()}) as Map;
    mermaid = (r['mermaid'] as String?) ?? '';
    diagramSvg = (r['svg'] as String?) ?? '';
    diagramDrawio = (r['drawio'] as String?) ?? '';
    diagramGraph = r['graph'] is Map
        ? Map<String, dynamic>.from(r['graph'] as Map)
        : null;
  }

  Future<void> saveBytes(List<int> bytes, String filename, String mime) async {
    if (kIsWeb) {
      downloadFile(bytes, filename, mime);
      return;
    }
    await Share.shareXFiles(
      [XFile.fromData(Uint8List.fromList(bytes), mimeType: mime)],
      fileNameOverrides: [filename],
    );
  }

  Future<void> export(String type, String mime) async {
    final bytes = await api.download('$base/export.$type');
    await saveBytes(bytes, 'rapport.$type', mime);
  }

  Widget button(String label, Future<void> Function() f) =>
      FilledButton(onPressed: busy ? null : () => run(f), child: Text(label));

  @override
  Widget build(BuildContext context) => Page(bar: 'Outils', children: [
        if (busy) const LinearProgressIndicator(),
        title('Générer et compléter le rapport', 16),
        muted('$writtenCount / $totalCount chapitres rédigés dans le rapport complet.'),
        gap,
        if (chapters.isEmpty) ...[
          muted('Aucun plan pour le moment. Tu peux rédiger par prompt ou générer le plan depuis les documents.'),
          gap,
          button('Générer le plan depuis les documents', generatePlan),
          gap,
        ],
        if (chapters.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final ch in chapters)
                ActionChip(
                  label: Text('${ch['title']}'),
                  onPressed: () => setState(() {
                    generationTitle.text = ch['title'] as String;
                    draftChapterId = ch['id'] as int;
                    generatedChapter = '';
                  }),
                ),
            ],
          ),
          gap,
        ],
        TextField(
          controller: generationTitle,
          onChanged: (_) => setState(() {
            draftChapterId = null;
            generatedChapter = '';
          }),
          decoration: const InputDecoration(
            labelText: 'Titre du chapitre',
            hintText: 'Ex. Chapitre 2 — Étude de l’existant',
          ),
        ),
        gap,
        TextField(
          controller: generationInstructions,
          minLines: 3,
          maxLines: 6,
          decoration: const InputDecoration(
            labelText: 'Prompt de rédaction',
            hintText: 'Décris les points à développer, le style et la structure souhaités.',
          ),
        ),
        gap,
        button('Générer et ajouter au rapport', generateChapter),
        gap,
        OutlinedButton.icon(
          onPressed: busy ? null : openReport,
          icon: const Icon(Icons.menu_book),
          label: Text('Voir / Modifier le rapport complet ($writtenCount/$totalCount)'),
        ),
        if (generatedChapter.isNotEmpty) ...[
          gap,
          Box(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title('$generatedTitle · enregistré dans le rapport', 16),
                const SizedBox(height: 8),
                MarkdownBody(data: generatedChapter, selectable: true),
              ],
            ),
          ),
        ],
        gap,
        ExpansionTile(
          title: const Text('Question sur le projet (facultatif)'),
          children: [
            TextField(
              controller: question,
              decoration: const InputDecoration(labelText: 'Question pour l’assistant'),
            ),
            gap,
            button('Demander à l’assistant', ask),
            gap,
            MarkdownBody(data: answer, selectable: true),
            if (assistantSuggestion == 'generate_plan') ...[
              gap,
              button('Générer le plan du projet', generatePlan),
            ],
            if (assistantSuggestion == 'open_report') ...[
              gap,
              button('Ouvrir le rapport complet', openReport),
            ],
            for (final s in sources)
              ExpansionTile(title: Text('[${s['id']}] ${s['file']}'), children: [Text(s['excerpt'])]),
          ],
        ),
        gap,
        title('Diagramme visuel (style draw.io)', 16),
        muted('Génère un schéma visuel interactif exportable au format .drawio et .svg.'),
        gap,
        TextField(
          controller: request,
          decoration: const InputDecoration(
            labelText: 'Diagramme à générer',
            hintText: 'Ex. Architecture Flutter, FastAPI et PostgreSQL',
          ),
        ),
        gap,
        button('Générer le diagramme', draw),
        if (diagramGraph != null) ...[
          gap,
          DiagramViewer(graph: diagramGraph!, height: 380),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => showDiagramFullscreen(context, diagramGraph!),
                icon: const Icon(Icons.open_in_full),
                label: const Text('Plein écran'),
              ),
              FilledButton.icon(
                onPressed: diagramDrawio.isEmpty
                    ? null
                    : () => run(() => saveBytes(
                          utf8.encode(diagramDrawio),
                          'diagramme.drawio',
                          'application/xml',
                        )),
                icon: const Icon(Icons.account_tree),
                label: const Text('Télécharger .drawio'),
              ),
              OutlinedButton.icon(
                onPressed: diagramSvg.isEmpty
                    ? null
                    : () => run(() => saveBytes(
                          utf8.encode(diagramSvg),
                          'diagramme.svg',
                          'image/svg+xml',
                        )),
                icon: const Icon(Icons.image),
                label: const Text('Télécharger .svg'),
              ),
            ],
          ),
          if (mermaid.isNotEmpty)
            ExpansionTile(
              title: const Text('Code Mermaid (optionnel)'),
              children: [
                SelectableText(mermaid),
                TextButton(
                  onPressed: () => Clipboard.setData(ClipboardData(text: mermaid)),
                  child: const Text('Copier le code'),
                ),
              ],
            ),
        ],
        gap,
        title('Exporter le rapport complet', 16),
        gap,
        button(
          'Télécharger en Word (.docx)',
          () => export(
            'docx',
            'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
          ),
        ),
        gap,
        button('Télécharger en PDF', () => export('pdf', 'application/pdf')),
        gap,
        button('Télécharger en LaTeX', () => export('tex', 'application/x-tex')),
      ]);
}
