import 'package:flutter/material.dart' hide Page;
import '../core/api.dart' as api;
import '../shared/widgets.dart';
import '../shared/busy.dart';
import 'supervisor.dart';

class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});
  @override
  State<GroupsScreen> createState() => _GroupsState();
}

class _GroupsState extends State<GroupsScreen> with Busy {
  final name = TextEditingController(), studentEmail = TextEditingController();
  List groups = [];
  List students = [];
  int? selected;
  int? selectedStudentId;

  @override
  void initState() {
    super.initState();
    run(load);
  }

  @override
  void dispose() {
    name.dispose();
    studentEmail.dispose();
    super.dispose();
  }

  Future<void> load() async {
    groups = await api.get('/supervisor/groups') as List;
    final supervised = await api.get('/supervisor/students') as List;
    final seen = <int>{};
    students = supervised.where((student) => seen.add(student['student_id'] as int)).toList();
    if (selectedStudentId != null &&
        !students.any((student) => student['student_id'] == selectedStudentId)) {
      selectedStudentId = null;
    }
  }

  Future<void> create() async {
    final created = await api.post('/supervisor/groups', {'name': name.text.trim()});
    selected = created['id'] as int;
    name.clear();
    await load();
    if (mounted) toast(context, 'Groupe créé.');
  }

  Future<void> add() async {
    if (selected == null) throw 'Choisis d’abord un groupe.';
    final email = studentEmail.text.trim();
    final suggested = students.where((student) => student['student_id'] == selectedStudentId);
    final Map<String, dynamic> body = selectedStudentId != null && suggested.isNotEmpty &&
            email.toLowerCase() == suggested.first['student_email'].toString().toLowerCase()
        ? {'student_id': selectedStudentId}
        : {'email': email};
    if (email.isEmpty) throw 'Saisis ou choisis l’adresse e-mail de l’étudiant.';
    final r = await api.post('/supervisor/groups/$selected/members', body) as Map;
    studentEmail.clear();
    selectedStudentId = null;
    await load();
    if (!mounted) return;
    final linked = (r['linked_projects'] as int?) ?? 0;
    final total = (r['total_projects'] as int?) ?? 0;
    if (linked > 0) {
      toast(context, 'Étudiant ajouté et $linked projet(s) lié(s).');
    } else if (total > 0) {
      toast(context, 'Étudiant ajouté au groupe ($total projet(s) suivi(s)).');
    } else {
      toast(context, 'Étudiant ajouté (aucun projet disponible à lier pour le moment).');
    }
  }

  @override
  Widget build(BuildContext context) => Page(bar: 'Groupes', children: [
        Row(children: [
          Expanded(child: title('Groupes', 16)),
          IconButton(
            tooltip: 'Actualiser les groupes et étudiants',
            onPressed: busy ? null : () => run(load),
            icon: const Icon(Icons.refresh),
          ),
        ]),
        if (busy) const LinearProgressIndicator(),
        for (final g in groups)
          Box(
            selected: g['id'] == selected,
            onTap: () => setState(() => selected = g['id']),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title('${g['name']} (${g['year']})', 16),
                const SizedBox(height: 6),
                if (((g['member_details'] as List?) ?? const []).isEmpty)
                  muted((g['members'] as List).isEmpty
                      ? 'Aucun membre pour le moment.'
                      : (g['members'] as List).join(', ')),
                for (final member in (g['member_details'] as List?) ?? const []) ...[
                  Text('${member['name']} · ${member['email']}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  for (final proj in (member['projects'] as List?) ?? const [])
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: ActionChip(
                        avatar: const Icon(Icons.description, size: 16),
                        label: Text('${proj['project']}'),
                        onPressed: () => go(context, SupervisedProjectScreen(project: proj as Map)),
                      ),
                    ),
                  if (((member['projects'] as List?) ?? const []).isEmpty)
                    muted('Aucun projet créé pour le moment.'),
                  const SizedBox(height: 6),
                ],
              ],
            ),
          ),
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Nom du nouveau groupe')),
        gap,
        FilledButton(onPressed: busy ? null : () => run(create), child: const Text('Créer le groupe')),
        gap,
        if (students.isEmpty)
          muted('Tu peux saisir l’adresse d’un compte étudiant existant.'),
        if (students.isNotEmpty) ...[
          DropdownButtonFormField<int>(
            initialValue: selectedStudentId,
            decoration: const InputDecoration(labelText: 'Étudiant à ajouter au groupe'),
            items: [
              for (final student in students)
                DropdownMenuItem<int>(
                  value: student['student_id'] as int,
                  child: Text('${student['student']} · ${student['student_email']}'),
                ),
            ],
            onChanged: busy
                ? null
                : (studentId) => setState(() {
                    selectedStudentId = studentId;
                    final match = students.where((student) => student['student_id'] == studentId);
                    studentEmail.text = match.isEmpty ? '' : match.first['student_email'] as String;
                  }),
          ),
          gap,
        ],
        TextField(
          controller: studentEmail,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (_) => setState(() => selectedStudentId = null),
          decoration: const InputDecoration(labelText: 'Adresse e-mail de l’étudiant'),
        ),
        gap,
        FilledButton(
          onPressed: busy || selected == null || studentEmail.text.trim().isEmpty
              ? null
              : () => run(add),
          child: const Text('Ajouter au groupe choisi'),
        ),
      ]);
}
