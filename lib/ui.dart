import 'package:flutter/material.dart';

const purple = Color(0xFF5B2A9D);
const pink = Color(0xFFE5397F);
const orange = Color(0xFFF57C00);
const yellow = Color(0xFFFFD23F);
const green = Color(0xFF2E9E5B);
const red = Color(0xFFD64545);

const _palette = [
  Color(0xFF1E88E5),
  pink,
  orange,
  Color(0xFF00897B),
  Color(0xFF8E44AD),
  Color(0xFF5C6BC0),
];

Color colorFor(int i) => _palette[i % _palette.length];

final appTheme = ThemeData(
  colorScheme: ColorScheme.fromSeed(seedColor: purple, primary: purple),
  scaffoldBackgroundColor: Colors.transparent,
  appBarTheme: const AppBarTheme(
    backgroundColor: Colors.transparent,
    foregroundColor: Colors.white,
    centerTitle: true,
    titleTextStyle: TextStyle(
        fontSize: 24, fontWeight: FontWeight.w900, color: Colors.white),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: pink,
      foregroundColor: Colors.white,
      minimumSize: const Size(64, 52),
      textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
    ),
  ),
);

/// Degradê atrás de todas as telas.
class Background extends StatelessWidget {
  const Background({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [purple, Color(0xFF8E2C8F), Color(0xFFD1466A)],
          ),
        ),
        child: child,
      );
}

class Screen extends StatelessWidget {
  const Screen({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
              padding: const EdgeInsets.all(12), children: children),
        ),
      );
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
        color: Colors.white,
        margin: const EdgeInsets.symmetric(vertical: 8),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children),
        ),
      );
}

class Logo extends StatelessWidget {
  const Logo({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Column(children: [
          Icon(Icons.hourglass_bottom, size: 64, color: yellow),
          Text('Linha do Tempo',
              style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w900,
                  color: Colors.white)),
          Text('Quem sabe o que veio primeiro?',
              style: TextStyle(fontSize: 16, color: Colors.white)),
        ]),
      );
}

class Badge0 extends StatelessWidget {
  const Badge0({super.key, required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        backgroundColor: color,
        foregroundColor: Colors.white,
        child: Text(label.isEmpty ? '?' : label.characters.first.toUpperCase()),
      );
}

class FactCard extends StatelessWidget {
  const FactCard(
      {super.key,
      required this.position,
      required this.text,
      required this.color,
      required this.trailing});
  final int position;
  final String text;
  final Color color;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => Card(
        color: color,
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: Colors.white,
            foregroundColor: color,
            child: Text('$position',
                style: const TextStyle(fontWeight: FontWeight.w900)),
          ),
          title: Text(text,
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold)),
          trailing: trailing,
        ),
      );
}

/// Cronômetro grande, que muda de cor quando o tempo está acabando.
class Countdown extends StatelessWidget {
  const Countdown({super.key, required this.left, required this.total});
  final int left;
  final int total;

  @override
  Widget build(BuildContext context) {
    final color = left <= 10 ? const Color(0xFFFF5252) : yellow;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.timer, color: color, size: 36),
          const SizedBox(width: 8),
          Text('${left}s',
              style: TextStyle(
                  fontSize: 40, fontWeight: FontWeight.w900, color: color)),
        ]),
        LinearProgressIndicator(
          value: left / total,
          minHeight: 10,
          borderRadius: BorderRadius.circular(8),
          color: color,
          backgroundColor: Colors.white24,
        ),
      ]),
    );
  }
}
