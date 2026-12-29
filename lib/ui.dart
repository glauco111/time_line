import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

final appTheme = () {
  final base = ThemeData(
    fontFamily: 'Fredoka',
    colorScheme: ColorScheme.fromSeed(seedColor: purple, primary: purple),
  );
  return base.copyWith(
    scaffoldBackgroundColor: Colors.transparent,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: Colors.white,
      centerTitle: true,
      titleTextStyle: const TextStyle(
          fontFamily: 'Fredoka',
          fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: pink,
        foregroundColor: Colors.white,
        elevation: 6,
        shadowColor: Colors.black54,
        minimumSize: const Size(64, 56),
        textStyle: const TextStyle(
            fontFamily: 'Fredoka',
            fontSize: 20,
            fontWeight: FontWeight.w600),
      ),
    ),
  );
}();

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
        child: Stack(fit: StackFit.expand, children: [
          const Positioned(top: -60, right: -50, child: _Bubble(200)),
          const Positioned(top: 260, left: -80, child: _Bubble(170)),
          const Positioned(bottom: -70, right: -30, child: _Bubble(240)),
          child,
        ]),
      );
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.size);
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
            shape: BoxShape.circle, color: Color(0x14FFFFFF)),
      );
}

/// Faz o conteúdo surgir deslizando; [index] cria o efeito em cascata.
class Entrance extends StatelessWidget {
  const Entrance({super.key, required this.child, this.index = 0});
  final Widget child;
  final int index;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 350 + index * 110),
        curve: Curves.easeOutBack,
        builder: (context, v, child) => Opacity(
          opacity: v.clamp(0.0, 1.0),
          child:
              Transform.translate(offset: Offset(0, 30 * (1 - v)), child: child),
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
        elevation: 8,
        shadowColor: Colors.black45,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        margin: const EdgeInsets.symmetric(vertical: 8),
        child: Padding(
          padding: const EdgeInsets.all(18),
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
          Entrance(
              child:
                  Icon(Icons.hourglass_bottom, size: 72, color: yellow)),
          FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Quem Veio Primeiro?',
                  style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w900,
                      color: Colors.white))),
          Text('O jogo da linha do tempo',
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
      required this.trailing,
      this.fill = false});

  /// Ocupa a altura que receber, diminuindo a letra se for preciso.
  final bool fill;
  final int position;
  final String text;
  final Color color;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
        fontSize: 16, color: Colors.white, fontWeight: FontWeight.w600);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: fill ? 3 : 5),
      child: Material(
        elevation: fill ? 3 : 5,
        shadowColor: Colors.black54,
        borderRadius: BorderRadius.circular(fill ? 14 : 18),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
                colors: [color, Color.lerp(color, Colors.white, 0.25)!]),
          ),
          child: Padding(
            padding: fill
                ? const EdgeInsets.symmetric(horizontal: 10, vertical: 2)
                : const EdgeInsets.all(12),
            child: Row(children: [
              CircleAvatar(
                radius: fill ? 14 : 20,
                backgroundColor: Colors.white,
                foregroundColor: color,
                child: Text('$position',
                    style: TextStyle(
                        fontSize: fill ? 15 : 18,
                        fontWeight: FontWeight.w700)),
              ),
              SizedBox(width: fill ? 8 : 12),
              Expanded(
                child: fill
                    ? _FitText(text, style: style)
                    : Text(text, style: style),
              ),
              const SizedBox(width: 8),
              trailing,
            ]),
          ),
        ),
      ),
    );
  }
}

/// Texto que usa a maior letra (até a do estilo) que couber no espaço.
class _FitText extends StatelessWidget {
  const _FitText(this.text, {required this.style});
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, box) {
        final base = DefaultTextStyle.of(context).style.merge(style);
        final scaler = MediaQuery.textScalerOf(context);
        var size = style.fontSize!;
        while (size > 10) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: base.copyWith(fontSize: size)),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
          )..layout(maxWidth: box.maxWidth);
          final height = painter.height;
          painter.dispose();
          if (height <= box.maxHeight) break;
          size -= 0.5;
        }
        return Align(
          alignment: Alignment.centerLeft,
          child: Text(text,
              style: base.copyWith(fontSize: size),
              overflow: TextOverflow.fade),
        );
      });
}

/// Cronômetro grande, que muda de cor quando o tempo está acabando.
class Countdown extends StatelessWidget {
  const Countdown(
      {super.key,
      required this.left,
      required this.total,
      this.compact = false});
  final bool compact;
  final int left;
  final int total;

  @override
  Widget build(BuildContext context) {
    final color = left <= 10 ? const Color(0xFFFF5252) : yellow;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, compact ? 4 : 8),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.timer, color: color, size: compact ? 22 : 36),
          const SizedBox(width: 8),
          Text('${left}s',
              style: TextStyle(
                  fontSize: compact ? 24 : 40,
                  fontWeight: FontWeight.w900,
                  color: color)),
        ]),
        LinearProgressIndicator(
          value: left / total,
          minHeight: compact ? 6 : 10,
          borderRadius: BorderRadius.circular(8),
          color: color,
          backgroundColor: Colors.white24,
        ),
      ]),
    );
  }
}

/// Código da sala em blocos grandes, com botão de copiar.
class RoomCode extends StatelessWidget {
  const RoomCode({super.key, required this.code});
  final String code;

  @override
  Widget build(BuildContext context) => Column(children: [
        const Text('Código da sala', style: TextStyle(fontSize: 18)),
        const SizedBox(height: 8),
        FittedBox(
          child: Row(children: [
            for (final (i, letter) in code.split('').indexed)
              Entrance(
                index: i,
                child: Container(
                  width: 52,
                  height: 62,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: colorFor(i),
                      borderRadius: BorderRadius.circular(12)),
                  child: Text(letter,
                      style: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w700,
                          color: Colors.white)),
                ),
              ),
          ]),
        ),
        TextButton.icon(
          onPressed: () => Clipboard.setData(ClipboardData(text: code)),
          icon: const Icon(Icons.copy),
          label: const Text('Copiar'),
        ),
      ]);
}

/// Pódio dos três primeiros. Empatados ficam com a mesma colocação.
class Podium extends StatelessWidget {
  const Podium({super.key, required this.ranking});
  final List<dynamic> ranking;

  @override
  Widget build(BuildContext context) {
    // 2º à esquerda, 1º no meio, 3º à direita.
    final slots = [
      for (final i in [1, 0, 2])
        if (i < ranking.length) i,
    ];
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (final i in slots) Expanded(child: _step(i)),
    ]);
  }

  bool _beats(dynamic a, dynamic b) =>
      a['score'] > b['score'] ||
      (a['score'] == b['score'] && (a['time'] ?? 0) < (b['time'] ?? 0));

  Widget _step(int i) {
    final player = ranking[i];
    // Só divide a colocação quem empata nos pontos e também no tempo.
    final place = 1 + ranking.where((p) => _beats(p, player)).length;
    final color = place == 1
        ? yellow
        : place == 2
            ? const Color(0xFFCFD8DC)
            : const Color(0xFFE0A06B);
    return Entrance(
      index: 4 - place,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (place == 1)
            const Icon(Icons.emoji_events, size: 56, color: yellow),
          Badge0(label: '${player['name']}', color: colorFor(i)),
          Text('${player['name']}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700)),
          Container(
            height: place == 1 ? 140 : (place == 2 ? 104 : 78),
            width: double.infinity,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: FittedBox(
              child: Text('$placeº\n${player['score']} pts',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: purple,
                      fontSize: 22,
                      fontWeight: FontWeight.w700)),
            ),
          ),
        ]),
      ),
    );
  }
}

class Confetti extends StatefulWidget {
  const Confetti({super.key, required this.child});
  final Widget child;
  @override
  State<Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<Confetti> {
  final _controller =
      ConfettiController(duration: const Duration(seconds: 5));

  @override
  void initState() {
    super.initState();
    _controller.play();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        Align(
          alignment: Alignment.topCenter,
          child: ConfettiWidget(
            confettiController: _controller,
            blastDirectionality: BlastDirectionality.explosive,
            emissionFrequency: 0.06,
            numberOfParticles: 18,
            gravity: 0.2,
            colors: const [yellow, pink, orange, green, Colors.white],
          ),
        ),
      ]);
}

/// Tempo em milissegundos como "12,3s".
String formatTime(Object? ms) =>
    '${((ms is int ? ms : 0) / 1000).toStringAsFixed(1).replaceAll('.', ',')}s';

const _rules = [
  (
    Icons.group_add,
    'Monte a sala',
    'Um jogador cria a sala, escolhe de 3 a 10 rodadas e passa o código '
        'para os outros. São necessários pelo menos 2 jogadores.'
  ),
  (
    Icons.rocket_launch,
    'Fiquem prontos',
    'A carta só aparece quando todos tocam em "Estou pronto!".'
  ),
  (
    Icons.swap_vert,
    'Ordene os fatos',
    'Arraste os 6 acontecimentos: o mais antigo em cima e o mais recente '
        'embaixo. Toque em Confirmar antes que os 60 segundos acabem.'
  ),
  (
    Icons.star,
    'Pontuação',
    'Cada fato na posição certa vale 1 ponto.'
  ),
  (
    Icons.timer,
    'Desempate',
    'Se houver empate nos pontos, fica na frente quem somou menos tempo de '
        'resposta. Rodada sem resposta conta 60 segundos.'
  ),
];

void showHelp(BuildContext context) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Como jogar'),
        content: SizedBox(
          width: 420,
          child: ListView(shrinkWrap: true, children: [
            for (final (i, (icon, title, text)) in _rules.indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: colorFor(i),
                  foregroundColor: Colors.white,
                  child: Icon(icon),
                ),
                title: Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(text),
              ),
          ]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Entendi!'),
          ),
        ],
      ),
    );
