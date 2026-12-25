import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart' hide Page;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import '../core/api.dart' as api;
import '../shared/busy.dart';
import '../shared/widgets.dart';
import 'report.dart';
import 'tools.dart';

/// Exécute un appel API avec indicateur d'attente et message d'erreur.
class StudentHome extends StatefulWidget {
  const StudentHome({super.key});
  @override
  State<StudentHome> createState() => _StudentHomeState();
}

class _StudentHomeState extends State<StudentHome> with Busy {
  final subject = TextEditingController(), supervisorEmail = TextEditingController();
  Map? project;
  List chapters = [];

  @override
  void initState() {
    super.initState();
    run(load);
  }

  @override
  void dispose() {
    subject.dispose();
    supervisorEmail.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final projects = await api.get('/projects') as List;
    if (projects.isEmpty) return;
    project = projects.last;
    chapters = await api.get('/projects/${project!['id']}/chapters');
  }

  Future<void> create() async {
    await api.post('/projects', {'title': subject.text.trim()});
    await load();
  }

  Future<void> assignSupervisor() async {
    final email = supervisorEmail.text.trim();
    if (email.isEmpty) throw 'Saisis l’adresse e-mail du compte Rapporti de l’encadrant.';
    await api.put('/projects/${project!['id']}/supervisor', {
      'email': email,
    });
    if (!mounted) return;
    supervisorEmail.clear();
    await load();
    if (!mounted) return;
    toast(context, 'Projet partagé avec l’encadrant.');
  }

  Future<void> import() async {
    final file = await openFile();
    if (file == null) return;
    final r = await api.upload('/projects/${project!['id']}/documents', await file.readAsBytes(), file.name);
    if (mounted) toast(context, '${r['filename']} indexé (${r['chunks']} extraits)');
  }

  Future<void> plan() async {
    await api.post('/projects/${project!['id']}/plan');
    await load();
  }

  @override
  Widget build(BuildContext context) => Page(bar: 'Mon rapport', children: [
        if (busy) const LinearProgressIndicator(),
        if (project == null) ...[
          TextField(controller: subject, decoration: const InputDecoration(labelText: 'Sujet du rapport')),
          gap,
          FilledButton(onPressed: busy ? null : () => run(create), child: const Text('Créer le projet')),
        ] else ...[
          title(project!['title']),
          gap,
          FilledButton(onPressed: busy ? null : () => run(import), child: const Text('Importer un document')),
          gap,
          OutlinedButton.icon(
            onPressed: () async {
              await Navigator.push<bool>(
                context,
                MaterialPageRoute(builder: (_) => ToolsScreen(projectId: project!['id'] as int)),
              );
              if (mounted) run(load);
            },
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Assistant IA, diagrammes et outils'),
          ),
          gap,
          OutlinedButton.icon(
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => FullReportScreen(projectId: project!['id'] as int)),
              );
              if (mounted) run(load);
            },
            icon: const Icon(Icons.menu_book),
            label: const Text('Voir / Modifier le rapport complet'),
          ),
          gap,
          if (project!['supervisor_id'] == null)
            muted('Ce projet n’est pas encore visible par l’encadrant. Associe-le avec son adresse de compte Rapporti.')
          else
            muted('Projet associé à un encadrant et visible dans son espace Étudiants.'),
          gap,
          TextField(
            controller: supervisorEmail,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
              labelText: 'E-mail du compte Rapporti de l’encadrant',
              hintText: 'encadrant@exemple.com',
            ),
          ),
          gap,
          OutlinedButton(
            onPressed: busy ? null : () => run(assignSupervisor),
            child: Text(project!['supervisor_id'] == null
                ? 'Partager le projet avec l’encadrant'
                : 'Changer l’encadrant du projet'),
          ),
          gap,
          if (chapters.isEmpty)
            FilledButton(onPressed: busy ? null : () => run(plan), child: const Text('Générer le plan')),
          for (final c in chapters)
            Box(
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => ChapterScreen(chapter: c)));
                if (mounted) run(load);
              },
              child: Text('${c['title']}${c['status'] == 'approved' ? '  ✓' : ''}'),
            ),
        ],
      ]);
}

class ChapterScreen extends StatefulWidget {
  const ChapterScreen({super.key, required this.chapter});
  final Map chapter;
  @override
  State<ChapterScreen> createState() => _ChapterState();
}

class _ChapterState extends State<ChapterScreen> with Busy {
  List versions = [];
  Map? version;
  bool submittedForReview = false;
  bool rejected = false;

  @override
  void initState() {
    super.initState();
    run(load);
  }

  Future<void> load() async {
    final all = await api.get('/chapters/${widget.chapter['id']}/versions') as List;
    versions = all;
    version = all.isEmpty ? null : all.first;
    final chapters = await api.get('/projects/${widget.chapter['project_id']}/chapters') as List;
    submittedForReview = chapters.any((c) =>
        c['id'] == widget.chapter['id'] && c['status'] == 'review');
    rejected = version != null && version!['accepted'] != true && chapters.any((c) =>
        c['id'] == widget.chapter['id'] && c['status'] == 'rejected');
  }

  Future<void> call(String path, [Map<String, dynamic> body = const {}]) => run(() async {
        await api.post(path, body);
        await load();
      });

  @override
  Widget build(BuildContext context) => Page(
        bar: widget.chapter['title'],
        bottom: version == null
            ? FilledButton(
                onPressed: busy ? null : () => call('/chapters/${widget.chapter['id']}/generate'),
                child: const Text('Générer le chapitre'),
              )
            : Column(mainAxisSize: MainAxisSize.min, children: [
                if (version!['accepted'] != true && !rejected)
                  Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                    FilledButton(
                      onPressed: busy ? null : () => call('/versions/${version!['id']}/accept'),
                      child: const Text('Accepter le résultat IA'),
                    ),
                    OutlinedButton(
                      onPressed: busy ? null : () => call('/versions/${version!['id']}/reject'),
                      child: const Text('Refuser le résultat'),
                    ),
                  ]),
                if (rejected) ...[
                  const Text('Résultat refusé. Il reste dans l’historique.'),
                  gap,
                  Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                    OutlinedButton(
                      onPressed: busy ? null : () => call('/versions/${version!['id']}/accept'),
                      child: const Text('Accepter quand même'),
                    ),
                    FilledButton(
                      onPressed: busy ? null : () => call('/chapters/${widget.chapter['id']}/generate'),
                      child: const Text('Générer une autre version'),
                    ),
                  ]),
                ],
                if (version!['accepted'] == true)
                  FilledButton.icon(
                    onPressed: busy || submittedForReview
                        ? null
                        : () => run(() async {
                              await api.post('/chapters/${widget.chapter['id']}/submit');
                              if (mounted) setState(() => submittedForReview = true);
                            }),
                    icon: const Icon(Icons.send),
                    label: Text(submittedForReview
                        ? 'Envoyé à l’encadrant'
                        : 'Envoyer à l’encadrant pour relecture'),
                  ),
              ]),
        children: [
          if (busy) const LinearProgressIndicator(),
          if (version != null) ...[
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final a in const {'rewrite': 'Réécrire', 'summarize': 'Résumer', 'expand': 'Développer', 'correct': 'Corriger'}.entries)
                ActionChip(label: Text(a.value), onPressed: () => call('/versions/${version!['id']}/ai', {'action': a.key})),
              ActionChip(
                avatar: const Icon(Icons.edit, size: 16),
                label: const Text('Modifier'),
                onPressed: () async {
                  final controller = TextEditingController(text: (version!['content'] ?? '') as String);
                  final updated = await showDialog<String>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text('Modifier : ${widget.chapter['title']}'),
                      content: SizedBox(
                        width: 680,
                        child: TextField(controller: controller, minLines: 10, maxLines: 20),
                      ),
                      actions: [
                        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Annuler')),
                        FilledButton(
                          onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
                          child: const Text('Enregistrer'),
                        ),
                      ],
                    ),
                  );
                  controller.dispose();
                  if (updated != null && updated.isNotEmpty) {
                    await call('/chapters/${widget.chapter['id']}/versions', {'content': updated});
                  }
                },
              ),
            ]),
            gap,
            MarkdownBody(data: version!['content'] ?? '', selectable: true),
            gap,
            title('Sources', 16),
            for (final s in version!['sources'])
              ExpansionTile(title: Text('[${s['id']}] ${s['file']}'), children: [Text(s['excerpt'])]),
            if (versions.length > 1) ...[
              gap,
              title('Historique des versions', 16),
              for (final saved in versions)
                ExpansionTile(
                  title: Text('Version ${saved['id']}${saved['accepted'] == true ? ' · acceptée' : ''}'),
                  subtitle: Text('${saved['created_at'] ?? ''}'),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: MarkdownBody(data: saved['content'] ?? '', selectable: true),
                    ),
                  ],
                ),
            ],
          ],
        ],
      );
}
