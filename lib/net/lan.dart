import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../game/room.dart';
import 'link.dart';

const bool lanSupported = true;
const int _gamePort = 4040;

Stream<Map<String, dynamic>> _lines(Socket socket) => socket
    .cast<List<int>>()
    .transform(utf8.decoder)
    .transform(const LineSplitter())
    .map((line) => jsonDecode(line) as Map<String, dynamic>);

class _LanPlayer implements PlayerLink {
  _LanPlayer(this._socket) {
    _socket.done.catchError((_) {});
    _lines(_socket).listen(_add, onDone: _lost, onError: (_) => _lost());
  }

  final Socket _socket;
  final _messages = StreamController<Map<String, dynamic>>();

  void _add(Map<String, dynamic> msg) {
    if (!_messages.isClosed) _messages.add(msg);
  }

  void _lost() =>
      _add({'type': 'error', 'message': 'Conexão com a sala perdida.'});

  @override
  Stream<Map<String, dynamic>> get messages => _messages.stream;

  @override
  void send(Map<String, Object?> msg) => _socket.writeln(jsonEncode(msg));

  @override
  Future<void> close() async {
    _messages.close();
    _socket.destroy();
  }
}

Future<_LanPlayer> _connect(String host, String name) async {
  final socket = await Socket.connect(host, _gamePort,
      timeout: const Duration(seconds: 5));
  return _LanPlayer(socket)..send({'type': 'join', 'name': name});
}

Future<Session> joinLan(String host, String name) async =>
    Session(link: await _connect(host.trim(), name));

Future<Session> hostLan(int rounds, String name) async {
  final sockets = <String, Socket>{};
  final room = GameRoom(
    rounds: rounds,
    send: (id, msg) => sockets[id]?.writeln(jsonEncode(msg)),
  );
  final server = await ServerSocket.bind(InternetAddress.anyIPv4, _gamePort);
  var count = 0;
  server.listen((socket) {
    final id = '${count++}';
    sockets[id] = socket;
    socket.done.catchError((_) {});
    void drop() {
      sockets.remove(id);
      room.onMessage(id, {'type': 'leave'});
      socket.destroy();
    }

    _lines(socket).listen((msg) => room.onMessage(id, msg),
        onDone: drop, onError: (_) => drop());
  });
  final interfaces =
      await NetworkInterface.list(type: InternetAddressType.IPv4);
  final ips = [for (final i in interfaces) ...i.addresses.map((a) => a.address)];
  return Session(
    link: await _connect('127.0.0.1', name),
    invite: 'IP da sala (use o da rede Wi-Fi):\n${ips.join('\n')}',
    next: room.next,
    onClose: () async {
      room.dispose();
      for (final socket in [...sockets.values]) {
        socket.destroy();
      }
      await server.close();
    },
  );
}
