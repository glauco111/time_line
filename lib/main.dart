import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'client.dart';
import 'server.dart';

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
  final _host = TextEditingController();
  int _rounds = 5;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _host.dispose();
    super.dispose();
  }

  Future<void> _enter({required bool create}) async {
    final name = _name.text.trim();
    if (name.isEmpty || (!create && _host.text.trim().isEmpty)) {
      _warn('Preencha o apelido (e o IP para entrar).');
      return;
    }
    setState(() => _busy = true);
    GameServer? server;
    final client = GameClient();
    try {
      var ips = <String>[];
      if (create) {
        server = GameServer(rounds: _rounds);
        await server.start();
        final interfaces =
            await NetworkInterface.list(type: InternetAddressType.IPv4);
        ips = [for (final i in interfaces) ...i.addresses.map((a) => a.address)];
      }
      await client.connect(create ? '127.0.0.1' : _host.text.trim(), name);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => GamePage(client: client, server: server, ips: ips),
        ),
      );
    } catch (e) {
      _warn('Não foi possível conectar: $e');
    } finally {
      client.dispose();
      await server?.stop();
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
            controller: _host,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'IP da sala'),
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
  const GamePage(
      {super.key, required this.client, this.server, required this.ips});
  final GameClient client;
  final GameServer? server;
  final List<String> ips;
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
    _sub = widget.client.messages.listen(_onMessage);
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
    widget.client.answer([for (final f in _facts) f['id'] as int]);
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
          if (widget.server != null)
            SelectableText(
                'IP da sala (use o da rede Wi-Fi):\n${widget.ips.join('\n')}'),
          const SizedBox(height: 16),
          for (final name in _msg['players'] as List)
            ListTile(leading: const Icon(Icons.person), title: Text('$name')),
          if (widget.server != null)
            FilledButton(
                onPressed: widget.server!.next, child: const Text('Começar'))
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
          if (widget.server != null)
            FilledButton(
              onPressed: widget.server!.next,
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
