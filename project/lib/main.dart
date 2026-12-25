import 'package:flutter/material.dart';
import 'core/theme.dart';
import 'features/login.dart';

void main() => runApp(const RapportiApp());

class RapportiApp extends StatelessWidget {
  const RapportiApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Rapporti',
        debugShowCheckedModeBanner: false,
        theme: appTheme,
        home: const LoginScreen(),
      );
}
