import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide Page;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:share_plus/share_plus.dart';

import '../core/api.dart' as api;
import '../shared/busy.dart';
import '../shared/download_file.dart';
import '../shared/widgets.dart';

class FullReportScreen extends StatefulWidget {
  const FullReportScreen({
    super.key,
    required this.projectId,
    this.readOnly = false,
  });
  final int projectId;
  final bool readOnly;

  @override
  State<FullReportScreen> createState() => _FullReportScreenState();
}

class _FullReportScreenState extends State<FullReportScreen> with Busy {
  Map? report;

  String get _base => '/projects/${widget.projectId}';

  @override
  void initState() {
    super.initState();
    run(load);
  }

  Future<void> load() async {
    report = await api.get('$_base/report') as Map;
  }

  Future<void> export(String type, String mime) async {
    final bytes = await api.download('$_base/export.$type');
    if (kIsWeb) {
      downloadFile(bytes, 'rapport.$type', mime);
      return;
    }
    await Share.shareXFiles(
      [XFile.fromData(Uint8List.fromList(bytes), mimeType: mime)],
      fileNameOverrides: ['rapport.$type'],
    );
  }

  Future<void> editChapter(Map chapter) async {
    final controller = TextEditingController(text: (chapter['content'] ?? '') as String);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Modifier : ${chapter['title']}'),
        content: SizedBox(
          width: 680,
          child: TextField(
            controller: controller,
            minLines: 10,
            maxLines: 20,
            decoration: const InputDecoration(
              hintText: 'Saisis ou complète le contenu Markdown du chapitre…',
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Enregistrer dans le rapport'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (saved == null || saved.isEmpty) return;
    await run(() async {
      await api.post('/chapters/${chapter['id']}/versions', {'content': saved});
      await load();
      if (mounted) toast(context, 'Rapport mis à jour.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final chapters = (report?['chapters'] as List?) ?? const [];
    final written = (report?['written_count'] as int?) ?? 0;
    final total = (report?['total_count'] as int?) ?? 0;
    final words = (report?['word_count'] as int?) ?? 0;

    return Page(
      bar: 'Rapport complet',
      children: [
        if (busy) const LinearProgressIndicator(),
        if (report != null) ...[
          title((report!['title'] as String?) ?? 'Mon rapport'),
          const SizedBox(height: 6),
          muted('$written / $total chapitres rédigés · $words mots'),
          gap,
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: busy || written == 0
                    ? null
                    : () => run(() => export(
                          'docx',
                          'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
                        )),
                icon: const Icon(Icons.description),
                label: const Text('Word (.docx)'),
              ),
              OutlinedButton.icon(
                onPressed: busy || written == 0
                    ? null
                    : () => run(() => export('pdf', 'application/pdf')),
                icon: const Icon(Icons.picture_as_pdf),
                label: const Text('PDF'),
              ),
              OutlinedButton.icon(
                onPressed: busy || written == 0
                    ? null
                    : () => run(() => export('tex', 'application/x-tex')),
                icon: const Icon(Icons.code),
                label: const Text('LaTeX'),
              ),
            ],
          ),
          gap,
          if (chapters.isEmpty)
            muted('Aucun chapitre dans le plan pour le moment.'),
          for (final raw in chapters)
            Builder(builder: (context) {
              final ch = raw as Map;
              final content = (ch['content'] ?? '') as String;
              final hasContent = content.trim().isNotEmpty;
              return Box(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: title((ch['title'] ?? '') as String, 16)),
                        if (ch['status'] != null)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Chip(
                              label: Text('${ch['status']}'),
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                        if (!widget.readOnly)
                          IconButton(
                            tooltip: hasContent ? 'Modifier ce chapitre' : 'Ajouter du texte',
                            onPressed: busy ? null : () => editChapter(ch),
                            icon: Icon(hasContent ? Icons.edit : Icons.add_box_outlined),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (!hasContent)
                      muted('Chapitre pas encore rédigé.')
                    else
                      MarkdownBody(data: content, selectable: true),
                  ],
                ),
              );
            }),
        ],
      ],
    );
  }
}
