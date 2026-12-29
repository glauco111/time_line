import 'dart:async';

import 'package:flutter/material.dart';

import 'net/lan.dart' if (dart.library.js_interop) 'net/lan_stub.dart';
import 'net/link.dart';
import 'net/online.dart';

void main() => runApp(MaterialApp(
      title: 'Linha do Tempo',
      theme: ThemeData(colorSchemeSeed: Colors.deepOrange),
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

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _enter({required bool create}) async {
    final name = _name.text.trim();
    final target = _target.text.trim();
    if (name.isEmpty || (!create && target.isEmpty)) {
      _warn('Preencha o apelido (e o código para entrar).');
      return;
    }
    setState(() => _busy = true);
    Session? session;
    try {
      session = create
          ? await (_lan ? hostLan(_rounds, name) : hostOnline(_rounds, name))
          : await (_lan ? joinLan(target, name) : joinOnline(target, name));
      if (!mounted) return;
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
      appBar: AppBar(title: const Text('Linha do Tempo')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          TextField(
            controller: _name,
            maxLength: 20,
            decoration: const InputDecoration(labelText: 'Seu apelido'),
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
          const Divider(height: 48),
          TextField(
            controller: _target,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
                labelText: _lan ? 'IP da sala' : 'Código da sala'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _busy ? null : () => _enter(create: false),
            child: const Text('Entrar na sala'),
          ),
        ],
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
  Map<String, dynamic> _msg = {'type': 'lobby', 'players': []};
  List<Map<String, dynamic>> _facts = [];
  int _left = 0;
  bool _sent = false;

  @override
  void initState() {
    super.initState();
    _sub = widget.session.link.messages.listen(_onMessage);
  }

  void _onMessage(Map<String, dynamic> msg) {
    setState(() {
      _msg = msg;
      if (msg['type'] == 'round') {
        _facts = List<Map<String, dynamic>>.from(msg['facts'] as List);
        _left = msg['seconds'] as int;
        _sent = false;
        _ticker?.cancel();
        _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
          setState(() => _left--);
          // Envia um pouco antes do fim para chegar a tempo no anfitrião.
          if (_left <= 2) _confirm();
        });
      } else {
        _ticker?.cancel();
      }
    });
  }

  void _confirm() {
    if (_sent) return;
    _sent = true;
    _ticker?.cancel();
    widget.session.link.send({
      'type': 'answer',
      'order': [for (final f in _facts) f['id'] as int],
    });
    setState(() {});
  }

  @override
  void dispose() {
    _sub?.cancel();
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(switch (_msg['type']) {
          'round' => 'Rodada ${_msg['round']}/${_msg['rounds']}',
          'result' => 'Resultado',
          'end' => 'Fim de jogo',
          _ => 'Sala',
        }),
      ),
      body: SafeArea(
        child: switch (_msg['type']) {
          'round' => _round(),
          'result' => _result(),
          'end' => ListView(children: _ranking()),
          'error' => Center(child: Text('${_msg['message']}')),
          _ => _lobby(),
        },
      ),
    );
  }

  Widget _lobby() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.session.invite != null)
            SelectableText(widget.session.invite!,
                style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          for (final name in _msg['players'] as List)
            ListTile(leading: const Icon(Icons.person), title: Text('$name')),
          if (widget.session.isHost)
            FilledButton(
                onPressed: widget.session.next, child: const Text('Começar'))
          else
            const Text('Aguardando o anfitrião começar...'),
        ],
      );

  Widget _round() => Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(_sent
                ? 'Resposta enviada. Aguardando os outros...'
                : 'Mais antigo em cima, mais recente embaixo. ${_left}s'),
          ),
          Expanded(
            child: AbsorbPointer(
              absorbing: _sent,
              child: ReorderableListView(
                onReorder: (from, to) => setState(() {
                  if (to > from) to--;
                  _facts.insert(to, _facts.removeAt(from));
                }),
                children: [
                  for (final f in _facts)
                    Card(
                      key: ValueKey(f['id']),
                      child: ListTile(title: Text('${f['text']}')),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton(
                onPressed: _sent ? null : _confirm,
                child: const Text('Confirmar')),
          ),
        ],
      );

  Widget _result() => ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text('Você fez ${_msg['points']} ponto(s)',
              style: Theme.of(context).textTheme.titleLarge),
          for (final f in _msg['correct'] as List)
            ListTile(
              dense: true,
              leading: Text((f['year'] as int) < 0
                  ? '${-(f['year'] as int)} a.C.'
                  : '${f['year']}'),
              title: Text('${f['text']}'),
            ),
          const Divider(),
          ..._ranking(),
          if (widget.session.isHost)
            FilledButton(
              onPressed: widget.session.next,
              child: Text(
                  _msg['last'] == true ? 'Ver placar final' : 'Próxima rodada'),
            ),
        ],
      );

  List<Widget> _ranking() => [
        for (final (i, p) in (_msg['ranking'] as List).indexed)
          ListTile(
            leading: Text('${i + 1}º'),
            title: Text('${p['name']}'),
            trailing: Text('${p['score']} pts'),
          ),
      ];
}
