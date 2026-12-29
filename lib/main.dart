import 'dart:async';

import 'package:flutter/material.dart';

import 'net/lan.dart' if (dart.library.js_interop) 'net/lan_stub.dart';
import 'net/link.dart';
import 'net/online.dart';
import 'ui.dart';

void main() => runApp(MaterialApp(
      title: 'Quem Veio Primeiro?',
      debugShowCheckedModeBanner: false,
      theme: appTheme,
      builder: (context, child) => Background(child: child!),
      home: const HomePage(),
    ));

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _name = TextEditingController();
  final _target = TextEditingController();
  bool _lan = false;
  int _rounds = 5;
  bool _busy = false;
  String? _nameError;
  String? _targetError;

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _enter({required bool create}) async {
    final name = _name.text.trim();
    final target = _target.text.trim();
    final nameError = name.isEmpty ? 'Preencha o apelido.' : null;
    final targetError = !create && target.isEmpty
        ? (_lan ? 'Informe o IP da sala.' : 'Informe o código da sala.')
        : null;
    setState(() {
      _nameError = nameError;
      _targetError = targetError;
      _busy = nameError == null && targetError == null;
    });
    if (!_busy) return;
    Session? session;
    try {
      session = create
          ? await (_lan ? hostLan(_rounds, name) : hostOnline(_rounds, name))
          : await (_lan ? joinLan(target, name) : joinOnline(target, name));
      // Só troca de tela se a sala aceitar o jogador.
      final (entered, answer) = await waitEntry(session);
      session = entered;
      if (!mounted) return;
      if (answer['type'] == 'error') {
        setState(() {
          final message = '${answer['message']}';
          if (answer['field'] == 'name') {
            _nameError = message;
          } else {
            _targetError = message;
          }
        });
        return;
      }
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => GamePage(session: session!)),
      );
    } catch (e) {
      _warn('Não foi possível conectar: $e');
    } finally {
      await session?.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  void _warn(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Screen(children: [
          const Logo(),
          Center(
            child: TextButton.icon(
              onPressed: () => showHelp(context),
              style: TextButton.styleFrom(foregroundColor: yellow),
              icon: const Icon(Icons.help_outline),
              label: const Text('Como jogar'),
            ),
          ),
          Panel(children: [
          TextField(
            controller: _name,
            maxLength: 20,
            decoration: InputDecoration(
                labelText: 'Seu apelido',
                errorText: _nameError,
                errorMaxLines: 2),
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
          ),
          if (lanSupported)
            SwitchListTile(
              title: const Text('Jogar na rede local (sem internet)'),
              value: _lan,
              onChanged: (v) => setState(() {
                _lan = v;
                _target.clear();
              }),
            ),
          Text('Rodadas: $_rounds'),
          Slider(
            value: _rounds.toDouble(),
            min: 3,
            max: 10,
            divisions: 7,
            label: '$_rounds',
            onChanged: (v) => setState(() => _rounds = v.round()),
          ),
          FilledButton(
            onPressed: _busy ? null : () => _enter(create: true),
            child: const Text('Criar sala'),
          ),
          ]),
          Panel(children: [
          TextField(
            controller: _target,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
                labelText: _lan ? 'IP da sala' : 'Código da sala',
                errorText: _targetError,
                errorMaxLines: 2),
            onChanged: (_) {
              if (_targetError != null) setState(() => _targetError = null);
            },
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _busy ? null : () => _enter(create: false),
            child: Text(_busy ? 'Conectando...' : 'Entrar na sala'),
          ),
          ]),
        ]),
      ),
    );
  }
}

class GamePage extends StatefulWidget {
  const GamePage({super.key, required this.session});
  final Session session;
  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> {
  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _ticker;
  Map<String, dynamic> _msg = {'type': 'lobby'};
  List<Map<String, dynamic>> _players = [];
  List<Map<String, dynamic>> _facts = [];
  int _left = 0;
  int _total = 1;
  bool _sent = false;
  final _clock = Stopwatch();
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _sub = widget.session.link.messages.listen(_onMessage);
    // Ao voltar para o app, pede o estado atual da sala.
    _lifecycle = AppLifecycleListener(
        onResume: () => widget.session.link.send({'type': 'rejoin'}));
  }

  late final AppLifecycleListener _lifecycle;

  /// Aba do resultado: as minhas respostas ou a ordem correta.
  bool _showMine = false;

  /// Aviso de reconexão em andamento.
  String? _status;

  Map<String, Object?>? _answer;

  /// Reenvio do que já está na tela: não pode desfazer o que o jogador fez.
  bool _resumed(Map<String, dynamic> msg) {
    if (msg['type'] != _msg['type']) return false;
    switch (msg['type']) {
      case 'round' when msg['round'] == _msg['round']:
        _left = msg['seconds'] as int;
        // A resposta pode ter se perdido na queda.
        if (_sent && msg['answered'] != true) {
          widget.session.link.send(_answer!);
        }
        return true;
      case 'result' when msg['round'] == _msg['round'] && msg['round'] != null:
        _ready = msg['ready'] as bool? ?? _ready;
        return true;
      case 'end':
        return true;
    }
    return false;
  }

  void _onMessage(Map<String, dynamic> msg) {
    setState(() {
      if (msg['type'] == 'connection') {
        _status = switch (msg['status']) {
          'offline' => 'Sem conexão. Reconectando...',
          'host' => 'Aguardando o anfitrião voltar...',
          _ => null,
        };
        return;
      }
      if (msg['type'] == 'error') _status = null;
      if (msg['type'] == 'ready_state') {
        _players = List<Map<String, dynamic>>.from(msg['players'] as List);
        _ready = msg['ready'] as bool? ?? _ready;
        return;
      }
      if (_resumed(msg)) return;
      _msg = msg;
      _ticker?.cancel();
      if (msg['type'] == 'result') {
        _ready = false;
        _showMine = false;
      }
      if (msg['type'] == 'round') {
        _facts = List<Map<String, dynamic>>.from(msg['facts'] as List);
        _left = msg['seconds'] as int;
        _total = msg['total'] as int? ?? _left;
        _sent = msg['answered'] == true;
        _ready = false;
        _players = [];
        _clock
          ..reset()
          ..start();
        _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
          setState(() => _left--);
          // Envia um pouco antes do fim para chegar a tempo no anfitrião.
          if (_left <= 2) _confirm();
        });
      }
    });
  }

  void _confirm() {
    if (_sent) return;
    _sent = true;
    _ticker?.cancel();
    _answer = {
      'type': 'answer',
      'order': [for (final f in _facts) f['id'] as int],
      'ms': _clock.elapsedMilliseconds,
    };
    widget.session.link.send(_answer!);
    setState(() {});
  }

  void _setReady() {
    widget.session.link.send({'type': 'ready'});
    setState(() => _ready = true);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _sub?.cancel();
    _ticker?.cancel();
    super.dispose();
  }

  /// Telas baixas (celular com as barras do navegador) pedem menos enfeite.
  bool get _compact => MediaQuery.sizeOf(context).height < 700;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: _compact ? 44 : null,
        title: Text(switch (_msg['type']) {
          'round' => 'Rodada ${_msg['round']}/${_msg['rounds']}',
          'result' => 'Resultado',
          'end' => 'Fim de jogo!',
          _ => 'Sala de espera',
        }),
      ),
      body: SafeArea(
        child: Column(children: [
          if (_status != null)
            Container(
              width: double.infinity,
              color: orange,
              padding: const EdgeInsets.all(8),
              child: Text(_status!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          Expanded(
            child: switch (_msg['type']) {
          'round' => _round(),
          'result' => _result(),
          'end' => Confetti(
              child: Screen(children: [
                Podium(ranking: _msg['ranking'] as List),
                Panel(children: _ranking()),
                FilledButton.icon(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.home),
                  label: const Text('Voltar ao início'),
                ),
              ]),
            ),
          'error' => Screen(children: [
              Panel(children: [Text('${_msg['message']}')]),
            ]),
          _ => _lobby(),
            },
          ),
        ]),
      ),
    );
  }

  Widget _lobby() => Screen(children: [
        if (widget.session.invite != null)
          Panel(children: [
            if (widget.session.invite!.startsWith('Código'))
              RoomCode(code: widget.session.invite!.split(': ').last)
            else
              SelectableText(widget.session.invite!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall),
          ]),
        Panel(children: [
          ..._readyList(),
          const SizedBox(height: 12),
          _readyButton('Estou pronto!'),
          if (_players.length < 2)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Chame pelo menos mais um jogador.',
                  textAlign: TextAlign.center),
            ),
        ]),
      ]);

  List<Widget> _readyList() => [
        for (final (i, p) in _players.indexed)
          ListTile(
            leading: Badge0(label: '${p['name']}', color: colorFor(i)),
            title: Text('${p['name']}'),
            trailing: Icon(
              p['ready'] == true ? Icons.check_circle : Icons.hourglass_top,
              color: p['ready'] == true ? green : orange,
            ),
          ),
      ];

  Widget _readyButton(String label) => FilledButton.icon(
        onPressed: _ready ? null : _setReady,
        icon: Icon(_ready ? Icons.hourglass_top : Icons.rocket_launch),
        label: Text(_ready ? 'Aguardando os outros...' : label),
      );

  Widget _round() => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(children: [
            Countdown(
                left: _left < 0 ? 0 : _left,
                total: _total,
                compact: _compact),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                _sent
                    ? 'Resposta enviada!'
                    : 'Arraste: mais antigo em cima, mais recente embaixo',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: _compact ? 12 : 14,
                    color: Colors.white,
                    fontWeight: FontWeight.bold),
              ),
            ),
            Expanded(
              child: AbsorbPointer(
                absorbing: _sent,
                child: LayoutBuilder(builder: (context, box) => _cards(box)),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(_compact ? 6 : 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: _compact
                      ? FilledButton.styleFrom(
                          minimumSize: const Size(64, 44))
                      : null,
                  onPressed: _sent ? null : _confirm,
                  icon: Icon(_sent ? Icons.hourglass_top : Icons.check),
                  label: Text(_sent ? 'Aguardando os outros...' : 'Confirmar'),
                ),
              ),
            ),
          ]),
        ),
      );

  /// Divide a altura livre entre os fatos, para todos aparecerem sem rolar.
  Widget _cards(BoxConstraints box) {
    const padding = 6.0;
    final share = (box.maxHeight - 2 * padding) / _facts.length;
    // Só em telas minúsculas (celular deitado) a lista precisa rolar.
    final scrolls = share < 40;
    final height = share.clamp(40.0, 84.0);
    return ReorderableListView(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: padding),
      physics: scrolls ? null : const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      proxyDecorator: (child, index, animation) =>
          Material(color: Colors.transparent, child: child),
      onReorder: (from, to) => setState(() {
        if (to > from) to--;
        _facts.insert(to, _facts.removeAt(from));
      }),
      children: [
        for (final (i, f) in _facts.indexed)
          _dragArea(
            key: ValueKey(f['id']),
            index: i,
            // Com rolagem, deslizar rola e segurar arrasta.
            hold: scrolls,
            child: SizedBox(
              height: height,
              child: FactCard(
                fill: true,
                position: i + 1,
                text: '${f['text']}',
                color: colorFor(f['id'] as int),
                trailing:
                    const Icon(Icons.drag_indicator, color: Colors.white),
              ),
            ),
          ),
      ],
    );
  }

  Widget _dragArea(
          {required Key key,
          required int index,
          required bool hold,
          required Widget child}) =>
      hold
          ? ReorderableDelayedDragStartListener(
              key: key, index: index, child: child)
          : ReorderableDragStartListener(key: key, index: index, child: child);

  Widget _result() {
    final correct = _msg['correct'] as List;
    final screen = Screen(children: [
      Text('Você fez ${_msg['points']} ponto(s)!',
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontSize: 28, fontWeight: FontWeight.w900, color: yellow)),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: SegmentedButton<bool>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            backgroundColor: Colors.white24,
            foregroundColor: Colors.white,
            selectedBackgroundColor: Colors.white,
            selectedForegroundColor: Colors.black87,
            side: const BorderSide(color: Colors.white),
          ),
          segments: const [
            ButtonSegment(value: true, label: Text('Minhas Respostas')),
            ButtonSegment(value: false, label: Text('Ordem Correta')),
          ],
          selected: {_showMine},
          onSelectionChanged: (v) => setState(() => _showMine = v.first),
        ),
      ),
      if (_showMine && _sentOrder.isEmpty)
        const Text('Você não respondeu nesta rodada.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: Colors.white)),
      for (final (i, f) in (_showMine ? _myAnswer(correct) : correct).indexed)
        Entrance(
          key: ValueKey('$_showMine$i'),
          index: i,
          child: FactCard(
            position: i + 1,
            text: '${_year(f['year'] as int)} · ${f['text']}',
            // Verde se você colocou este fato na posição certa.
            color: _hit(correct, f['text']) ? green : red,
            trailing: Icon(
                _hit(correct, f['text']) ? Icons.check_circle : Icons.cancel,
                color: Colors.white),
          ),
        ),
      Panel(children: [
        ..._ranking(),
        const SizedBox(height: 12),
        if (_msg['last'] != true) ...[
          ..._readyList(),
          _readyButton('Pronto para a próxima!'),
        ] else if (widget.session.isHost)
          FilledButton.icon(
            onPressed: widget.session.next,
            icon: const Icon(Icons.emoji_events),
            label: const Text('Ver placar final'),
          )
        else
          const Text('Aguardando o placar final...'),
      ]),
    ]);
    return _msg['points'] == correct.length ? Confetti(child: screen) : screen;
  }

  /// Fatos na ordem que o anfitrião recebeu de você.
  List<Object?> get _sentOrder => _msg.containsKey('mine')
      ? (_msg['mine'] as List? ?? const [])
      : [for (final f in _facts) f['text']];

  /// Os fatos na ordem que você enviou.
  List<dynamic> _myAnswer(List<dynamic> correct) => [
        for (final text in _sentOrder)
          correct.firstWhere((f) => f['text'] == text),
      ];

  bool _hit(List<dynamic> correct, Object? text) {
    final i = correct.indexWhere((f) => f['text'] == text);
    return i < _sentOrder.length && _sentOrder[i] == text;
  }

  String _year(int year) => year < 0 ? '${-year} a.C.' : '$year';

  List<Widget> _ranking() => [
        for (final (i, p) in (_msg['ranking'] as List).indexed)
          ListTile(
            leading: Icon(Icons.military_tech,
                size: 32,
                color: i == 0
                    ? yellow
                    : i == 1
                        ? Colors.blueGrey
                        : i == 2
                            ? Colors.brown
                            : Colors.grey.shade300),
            title: Text('${i + 1}º ${p['name']}'),
            subtitle: Text('Tempo total: ${formatTime(p['time'])}'),
            trailing: Text('${p['score']} pts',
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold)),
          ),
      ];
}
