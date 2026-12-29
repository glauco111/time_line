import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'server.dart';

/// Transporte por TCP na rede local. Para Bluetooth ou online,
/// basta criar outra classe com os mesmos métodos.
class GameClient {
  Socket? _socket;
  final _messages = StreamController<Map<String, dynamic>>();

  Stream<Map<String, dynamic>> get messages => _messages.stream;

  Future<void> connect(String host, String name, {int port = gamePort}) async {
    final socket = await Socket.connect(host, port,
        timeout: const Duration(seconds: 5));
    _socket = socket;
    socket.done.catchError((_) {});
    socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) => _add(jsonDecode(line) as Map<String, dynamic>),
          onDone: _lost,
          onError: (_) => _lost(),
        );
    _send({'type': 'join', 'name': name});
  }

  void answer(List<int> order) => _send({'type': 'answer', 'order': order});

  void _send(Map<String, Object?> msg) => _socket?.writeln(jsonEncode(msg));

  void _add(Map<String, dynamic> msg) {
    if (!_messages.isClosed) _messages.add(msg);
  }

  void _lost() =>
      _add({'type': 'error', 'message': 'Conexão com a sala perdida.'});

  void dispose() {
    _messages.close();
    _socket?.destroy();
  }
}
