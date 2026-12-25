import 'package:flutter/material.dart' hide Page;
import '../core/api.dart' as api;
import '../shared/widgets.dart';
import 'student.dart';
import 'supervisor.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginState();
}

class _LoginState extends State<LoginScreen> {
  final name = TextEditingController(), email = TextEditingController(), password = TextEditingController();
  bool signUp = true, student = true, busy = false;

  Future<void> submit() async {
    setState(() => busy = true);
    try {
      final r = await api.post(signUp ? '/auth/register' : '/auth/login', {
        'email': email.text.trim(),
        'password': password.text,
        if (signUp) 'name': name.text.trim(),
        if (signUp) 'role': student ? 'student' : 'supervisor',
      });
      api.token = r['token'];
      api.userName = r['name'];
      if (mounted) go(context, r['role'] == 'student' ? const StudentHome() : const SupervisorShell());
    } catch (e) {
      if (mounted) toast(context, '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Page(
        bar: 'Rapporti',
        bottom: FilledButton(onPressed: busy ? null : submit, child: Text(signUp ? 'Créer mon compte' : 'Se connecter')),
        children: [
          SwitchListTile(title: const Text('Nouveau compte'), value: signUp, onChanged: (v) => setState(() => signUp = v)),
          if (signUp) ...[
            SwitchListTile(title: const Text('Je suis étudiant'), value: student, onChanged: (v) => setState(() => student = v)),
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Prénom et nom')),
            gap,
          ],
          TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'E-mail')),
          gap,
          TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'Mot de passe (8 caractères min.)')),
        ],
      );
}
