import 'package:flutter/material.dart';
import '../core/theme.dart';

void go(BuildContext c, Widget page) =>
    Navigator.push(c, MaterialPageRoute(builder: (_) => page));

void toast(BuildContext c, String text) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(text)));

Widget title(String t, [double size = 22]) => Text(t,
    style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: ink));

Widget muted(String t) => Text(t, style: const TextStyle(color: grey, height: 1.4));

const gap = SizedBox(height: 16);

class Box extends StatelessWidget {
  const Box({super.key, required this.child, this.onTap, this.selected = false});
  final Widget child;
  final VoidCallback? onTap;
  final bool selected;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: selected ? soft : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: selected ? indigo : line),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(14), child: child),
          ),
        ),
      );
}

class Badge2 extends StatelessWidget {
  const Badge2(this.text, this.color, {super.key});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
            color: color.withAlpha(30), borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: TextStyle(color: color, fontSize: 12)),
      );
}

/// Page commune : contenu défilant + bouton en bas.
class Page extends StatelessWidget {
  const Page({super.key, this.bar, required this.children, this.bottom});
  final String? bar;
  final List<Widget> children;
  final Widget? bottom;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: bar == null ? null : AppBar(title: Text(bar!)),
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.all(20), children: children),
            ),
            if (bottom != null)
              Padding(padding: const EdgeInsets.all(20), child: bottom),
          ]),
        ),
      );
}
