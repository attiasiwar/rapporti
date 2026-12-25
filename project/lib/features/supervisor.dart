import 'package:flutter/material.dart' hide Page;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../core/api.dart' as api;
import '../core/theme.dart';
import '../shared/busy.dart';
import '../shared/widgets.dart';
import 'groups.dart';
import 'report.dart';

class SupervisorShell extends StatefulWidget {
  const SupervisorShell({super.key});

  @override
  State<SupervisorShell> createState() => _SupervisorShellState();
}

class _SupervisorShellState extends State<SupervisorShell> {
  int tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: [
          const StudentsTab(),
          const PendingTab(),
          const GroupsScreen(),
          Page(
            children: [
              title(api.userName?.trim().isNotEmpty == true ? api.userName! : 'Encadrant'),
              muted('Encadrant'),
              gap,
              FilledButton.icon(
                onPressed: () {
                  api.token = null;
                  api.userName = null;
                  Navigator.of(context).popUntil((route) => route.isFirst);
                },
                icon: const Icon(Icons.logout),
                label: const Text('Se déconnecter'),
              ),
            ],
          ),
        ][tab],
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.groups), label: 'Étudiants'),
            NavigationDestination(icon: Icon(Icons.rate_review), label: 'À relire'),
            NavigationDestination(icon: Icon(Icons.folder_shared), label: 'Groupes'),
            NavigationDestination(icon: Icon(Icons.person), label: 'Profil'),
          ],
        ),
      );
}

class StudentsTab extends StatefulWidget {
  const StudentsTab({super.key});

  @override
  State<StudentsTab> createState() => _StudentsTabState();
}

class _StudentsTabState extends State<StudentsTab> with Busy {
  final search = TextEditingController();
  final addEmail = TextEditingController();
  List projects = [];

  @override
  void initState() {
    super.initState();
    run(load);
  }

  @override
  void dispose() {
    search.dispose();
    addEmail.dispose();
    super.dispose();
  }

  Future<void> load() async => projects = await api.get('/supervisor/students') as List;

  Future<void> addByEmail() async {
    final email = addEmail.text.trim();
    if (email.isEmpty) throw 'Saisis l’adresse e-mail du compte étudiant.';
    final r = await api.post('/supervisor/students', {'email': email}) as Map;
    addEmail.clear();
    await load();
    if (!mounted) return;
    final linked = (r['linked_projects'] as int?) ?? 0;
    final total = (r['total_projects'] as int?) ?? 0;
    final other = (r['other_supervisor_projects'] as int?) ?? 0;
    if (linked > 0) {
      toast(context, '${r['student']} ajouté ($linked projet(s) lié(s)).');
    } else if (total > 0) {
      toast(context, '${r['student']} est déjà dans tes projets suivis.');
    } else if (other > 0) {
      toast(context, 'Le projet de ${r['student']} est déjà suivi par un autre encadrant.');
    } else {
      toast(context, '${r['student']} n’a pas encore créé de projet.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = search.text.trim().toLowerCase();
    final found = projects.where((p) =>
        '${p['student']} ${p['project']}'.toLowerCase().contains(q)).toList();
    return Page(
      children: [
        Row(children: [
          Expanded(child: title('Mes étudiants')),
          IconButton(
            tooltip: 'Actualiser les projets associés',
            onPressed: busy ? null : () => run(load),
            icon: const Icon(Icons.refresh),
          ),
        ]),
        muted('${api.userName ?? 'Encadrant'} · ${projects.length} projets suivis'),
        gap,
        Row(children: [
          Expanded(
            child: TextField(
              controller: addEmail,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.person_add),
                labelText: 'Ajouter un étudiant par e-mail',
                hintText: 'etudiant@exemple.com',
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 54,
            child: FilledButton(
              onPressed: busy ? null : () => run(addByEmail),
              style: FilledButton.styleFrom(minimumSize: const Size(96, 54)),
              child: const Text('Ajouter'),
            ),
          ),
        ]),
        gap,
        TextField(
          controller: search,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Rechercher un étudiant ou un projet',
          ),
        ),
        gap,
        if (busy) const LinearProgressIndicator(),
        if (!busy && found.isEmpty) muted('Aucun projet lié à ce compte.'),
        for (final p in found)
          Box(
            onTap: () => go(context, SupervisedProjectScreen(project: p)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              title(p['student'] ?? 'Étudiant', 16),
              muted(p['project'] ?? ''),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: (p['total'] as num? ?? 0) == 0
                    ? 0
                    : (p['validated'] as num? ?? 0) / (p['total'] as num),
                minHeight: 6,
              ),
              const SizedBox(height: 4),
              muted('${p['validated'] ?? 0} / ${p['total'] ?? 0} chapitres approuvés'),
              if (p['next'] != null)
                muted('Prochaine échéance : ${p['next']['title']} · ${p['next']['due']}'),
            ]),
          ),
      ],
    );
  }
}

class PendingTab extends StatefulWidget {
  const PendingTab({super.key});

  @override
  State<PendingTab> createState() => _PendingTabState();
}

class _PendingTabState extends State<PendingTab> with Busy {
  List pending = [];

  @override
  void initState() {
    super.initState();
    run(load);
  }

  Future<void> load() async {
    final projects = await api.get('/supervisor/students') as List;
    final items = [];
    for (final project in projects) {
      final chapters = await api.get('/projects/${project['project_id']}/chapters') as List;
      for (final chapter in chapters.where((c) => c['status'] == 'review')) {
        items.add({'project': project, 'chapter': chapter});
      }
    }
    pending = items;
  }

  @override
  Widget build(BuildContext context) => Page(children: [
        title('Chapitres à relire'),
        gap,
        if (busy) const LinearProgressIndicator(),
        if (!busy && pending.isEmpty) muted('Aucun chapitre en attente de relecture.'),
        for (final item in pending)
          Box(
            onTap: () async {
              await Navigator.push(context, MaterialPageRoute(
                builder: (_) => ReviewScreen(
                  projectName: item['project']['project'],
                  studentName: item['project']['student'],
                  chapter: item['chapter'],
                ),
              ));
              if (mounted) run(load);
            },
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              title(item['chapter']['title'], 16),
              muted('${item['project']['student']} · ${item['project']['project']}'),
            ]),
          ),
      ]);
}

class SupervisedProjectScreen extends StatefulWidget {
  const SupervisedProjectScreen({super.key, required this.project});
  final Map project;

  @override
  State<SupervisedProjectScreen> createState() => _SupervisedProjectState();
}

class _SupervisedProjectState extends State<SupervisedProjectScreen> with Busy {
  final deadlineTitle = TextEditingController();
  DateTime? deadlineDate;
  List chapters = [];
  List deadlines = [];
  List documents = [];

  @override
  void initState() {
    super.initState();
    run(load);
  }

  @override
  void dispose() {
    deadlineTitle.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final id = widget.project['project_id'];
    chapters = await api.get('/projects/$id/chapters') as List;
    deadlines = await api.get('/projects/$id/deadlines') as List;
    documents = await api.get('/projects/$id/documents') as List;
  }

  Future<void> pickDeadline() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: DateTime(now.year + 3),
    );
    if (selected != null && mounted) setState(() => deadlineDate = selected);
  }

  Future<void> createDeadline() async {
    if (deadlineTitle.text.trim().length < 2) {
      throw 'Le titre doit contenir au moins deux caractères.';
    }
    if (deadlineDate == null) throw 'Choisis une date pour cette échéance.';
    await api.post('/supervisor/deadlines', {
      'project_id': widget.project['project_id'],
      'title': deadlineTitle.text.trim(),
      'due': deadlineDate!.toIso8601String().split('T').first,
    });
    if (!mounted) return;
    deadlineTitle.clear();
    setState(() => deadlineDate = null);
    await load();
  }

  @override
  Widget build(BuildContext context) => Page(
        bar: widget.project['student'] ?? 'Projet',
        children: [
          title(widget.project['project'] ?? ''),
          if (busy) const LinearProgressIndicator(),
          gap,
          FilledButton.icon(
            onPressed: busy
                ? null
                : () => go(
                      context,
                      FullReportScreen(
                        projectId: widget.project['project_id'] as int,
                        readOnly: true,
                      ),
                    ),
            icon: const Icon(Icons.menu_book),
            label: const Text('Ouvrir le rapport complet'),
          ),
          gap,
          title('Documents importés', 16),
          if (!busy && documents.isEmpty) muted('Aucun document importé.'),
          for (final doc in documents)
            Box(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.description_outlined, color: indigo),
                title: Text('${doc['filename']}'),
                subtitle: Text('${doc['chunks']} extraits indexés'),
              ),
            ),
          gap,
          title('Chapitres', 16),
          if (!busy && chapters.isEmpty) muted('Aucun chapitre créé.'),
          for (final chapter in chapters)
            Box(
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(
                  builder: (_) => ReviewScreen(
                    projectName: widget.project['project'],
                    studentName: widget.project['student'],
                    chapter: chapter,
                  ),
                ));
                if (mounted) run(load);
              },
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(chapter['title']),
                subtitle: Text(chapter['status']),
                trailing: Icon(
                  chapter['status'] == 'review'
                      ? Icons.rate_review
                      : Icons.visibility_outlined,
                  color: indigo,
                ),
              ),
            ),
          title('Échéances', 16),
          if (!busy && deadlines.isEmpty) muted('Aucune échéance enregistrée.'),
          for (final deadline in deadlines)
            Box(child: ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(deadline['title']),
              subtitle: Text('${deadline['due']}'),
            )),
          gap,
          title('Ajouter une échéance', 16),
          TextField(
            controller: deadlineTitle,
            decoration: const InputDecoration(labelText: 'Nom de l’échéance'),
          ),
          gap,
          OutlinedButton.icon(
            onPressed: pickDeadline,
            icon: const Icon(Icons.calendar_month),
            label: Text(deadlineDate == null
                ? 'Choisir une date'
                : '${deadlineDate!.day.toString().padLeft(2, '0')}/${deadlineDate!.month.toString().padLeft(2, '0')}/${deadlineDate!.year}'),
          ),
          gap,
          FilledButton(
            onPressed: busy ? null : () => run(createDeadline),
            child: const Text('Enregistrer l’échéance'),
          ),
        ],
      );
}

class ReviewScreen extends StatefulWidget {
  const ReviewScreen({
    super.key,
    required this.projectName,
    required this.studentName,
    required this.chapter,
  });

  final String projectName;
  final String studentName;
  final Map chapter;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> with Busy {
  final comment = TextEditingController();
  List versions = [];
  List comments = [];

  @override
  void initState() {
    super.initState();
    run(load);
  }

  @override
  void dispose() {
    comment.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final id = widget.chapter['id'];
    versions = await api.get('/chapters/$id/versions') as List;
    comments = await api.get('/chapters/$id/comments') as List;
  }

  Future<void> decide(String status) async {
    final id = widget.chapter['id'];
    if (comment.text.trim().isNotEmpty) {
      await api.post('/chapters/$id/comments', {'text': comment.text.trim()});
    }
    await api.post('/chapters/$id/review', {'status': status});
    if (mounted) {
      toast(context, status == 'approved' ? 'Chapitre approuvé.' : 'Modifications demandées.');
      Navigator.pop(context);
    }
  }

  Future<void> sendCommentOnly() async {
    final text = comment.text.trim();
    if (text.isEmpty) throw 'Saisis un commentaire.';
    final id = widget.chapter['id'];
    await api.post('/chapters/$id/comments', {'text': text});
    comment.clear();
    await load();
    if (mounted) toast(context, 'Commentaire envoyé.');
  }

  @override
  Widget build(BuildContext context) {
    final version = versions.isEmpty ? null : versions.first;
    final inReview = widget.chapter['status'] == 'review';
    return Page(
      bar: widget.studentName,
      bottom: inReview
          ? Row(children: [
              Expanded(child: OutlinedButton(
                onPressed: busy ? null : () => run(() => decide('changes')),
                child: const Text('Demander des modifications'),
              )),
              const SizedBox(width: 8),
              Expanded(child: FilledButton(
                onPressed: busy ? null : () => run(() => decide('approved')),
                child: const Text('Approuver'),
              )),
            ])
          : FilledButton.icon(
              onPressed: busy ? null : () => run(sendCommentOnly),
              icon: const Icon(Icons.send),
              label: const Text('Envoyer le commentaire'),
            ),
      children: [
        title(widget.projectName),
        title(widget.chapter['title'], 18),
        if (!inReview)
          muted('Statut : ${widget.chapter['status']} · Lecture seule (l’étudiant ne l’a pas encore soumis pour validation).'),
        if (busy) const LinearProgressIndicator(),
        gap,
        if (!busy && version == null) muted('Aucune version rédigée pour le moment.'),
        if (version != null) MarkdownBody(data: version['content'] ?? '', selectable: true),
        if (version != null && ((version['sources'] as List?)?.isNotEmpty ?? false)) ...[
          gap,
          title('Sources utilisées', 16),
          for (final s in version['sources'])
            ExpansionTile(
              title: Text('[${s['id']}] ${s['file']}'),
              children: [Padding(padding: const EdgeInsets.all(12), child: Text(s['excerpt']))],
            ),
        ],
        gap,
        title('Commentaires', 16),
        for (final item in comments)
          Box(child: ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(item['author'] ?? 'Utilisateur'),
            subtitle: Text(item['text'] ?? ''),
          )),
        TextField(
          controller: comment,
          minLines: 1,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Ajouter un commentaire (facultatif)'),
        ),
      ],
    );
  }
}
