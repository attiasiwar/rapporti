import 'package:flutter/material.dart';
import '../core/api.dart' as api;
import '../shared/widgets.dart';
import '../shared/busy.dart';

class Comments extends StatefulWidget {
  const Comments({super.key, required this.chapterId});
  final int chapterId;
  @override
  State<Comments> createState() => _CommentsState();
}

class _CommentsState extends State<Comments> with Busy {
  final input = TextEditingController();
  List items = [];
  String get path => '/chapters/${widget.chapterId}/comments';

  @override
  void initState() {
    super.initState();
    run(load);
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> load() async => items = await api.get(path) as List;

  Future<void> send() async {
    if (input.text.trim().isEmpty) return;
    await api.post(path, {'text': input.text.trim()});
    input.clear();
    await load();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        title('Remarques', 16),
        gap,
        for (final c in items) Box(child: Text('${c['author']} : ${c['text']}')),
        TextField(
          controller: input,
          decoration: InputDecoration(
            hintText: 'Écrire une remarque',
            suffixIcon: IconButton(icon: const Icon(Icons.send), onPressed: () => run(send)),
          ),
        ),
      ]);
}
