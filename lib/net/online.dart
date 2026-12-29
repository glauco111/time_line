import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:mqtt_client/mqtt_client.dart';

import '../game/room.dart';
import 'link.dart';
import 'mqtt_io.dart' if (dart.library.js_interop) 'mqtt_web.dart';

// Broker público, apenas para testes: qualquer pessoa pode ler os tópicos.
const _url = 'wss://broker.emqx.io/mqtt';
const _port = 8084;
const _prefix = 'glauco/linhadotempo/v1';
/// Quanto se espera o anfitrião voltar.
const _hostGrace = Duration(seconds: 90);
const _letters = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

String _random(int length) {
  final r = Random.secure();
  return List.generate(length, (_) => _letters[r.nextInt(_letters.length)])
      .join();
}

/// Conexão com o broker, assinando um tópico.
class _Mqtt {
  _Mqtt(this.client);
  final MqttClient client;

  static Future<_Mqtt> open({
    required String willTopic,
    required Map<String, Object?> will,
    required List<String> topics,
    required void Function(String topic, Map<String, dynamic>) onMessage,
    required void Function() onDisconnected,
  }) async {
    final id = 'lt${_random(16)}';
    final client = createMqtt(_url, _port, id)
      ..logging(on: false)
      ..keepAlivePeriod = 20
      ..websocketProtocols = MqttClientConstants.protocolsSingleDefault
      ..setProtocolV311();
    client.connectionMessage = MqttConnectMessage()
        .withClientIdentifier(id)
        .startClean()
        .withWillTopic(willTopic)
        .withWillMessage(jsonEncode(will))
        .withWillQos(MqttQos.atLeastOnce);
    try {
      await client.connect().timeout(const Duration(seconds: 10));
      if (client.connectionStatus?.state != MqttConnectionState.connected) {
        throw Exception('sem conexão com o servidor');
      }
    } catch (_) {
      client.disconnect();
      rethrow;
    }
    // Percebe conexões mortas, comuns depois de o celular suspender o app.
    client.disconnectOnNoResponsePeriod = 10;
    client.onDisconnected = onDisconnected;
    client.updates!.listen((events) {
      for (final event in events) {
        final message = event.payload as MqttPublishMessage;
        try {
          onMessage(
              event.topic,
              jsonDecode(utf8.decode(message.payload.message))
                  as Map<String, dynamic>);
        } catch (_) {
          // Mensagem inválida é ignorada.
        }
      }
    });
    for (final topic in topics) {
      client.subscribe(topic, MqttQos.atLeastOnce);
    }
    return _Mqtt(client);
  }

  void publish(String topic, Map<String, Object?> msg) {
    if (client.connectionStatus?.state != MqttConnectionState.connected) return;
    final data = MqttClientPayloadBuilder()..addUTF8String(jsonEncode(msg));
    client.publishMessage(topic, MqttQos.atLeastOnce, data.payload!);
  }
}

/// Tenta abrir de novo por cerca de 90 segundos ou mais.
Future<_Mqtt?> _retry(
    Future<_Mqtt> Function() open, bool Function() stop) async {
  for (var i = 0; i < 45 && !stop(); i++) {
    try {
      return await open();
    } catch (_) {
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }
  return null;
}

class _OnlinePlayer implements PlayerLink {
  final _messages = StreamController<Map<String, dynamic>>();
  final _id = _random(12);
  late final String _room;
  late final String _toHost = '$_room/host';
  _Mqtt? _mqtt;
  Timer? _joinTimeout;
  Timer? _hostWait;
  Timer? _rejoinRetry;
  int _conn = 0;
  int _hostConn = 0;
  bool _joined = false;
  bool _closed = false;
  bool _reconnecting = false;

  Future<void> connect(String code, String name) async {
    _room = '$_prefix/$code';
    _mqtt = await _open();
    // Dá tempo de a inscrição valer antes de pedir para entrar.
    await Future<void>.delayed(const Duration(milliseconds: 800));
    send({'type': 'join', 'name': name});
    _joinTimeout = Timer(const Duration(seconds: 8),
        () => _error('Sala não encontrada.'));
  }

  Future<_Mqtt> _open() {
    final conn = ++_conn;
    return _Mqtt.open(
      willTopic: _toHost,
      will: {'from': _id, 'type': 'lost', 'conn': conn},
      topics: ['$_room/player/$_id', '$_room/all'],
      onMessage: _receive,
      onDisconnected: _reconnect,
    );
  }

  void _emit(Map<String, dynamic> msg) {
    if (!_messages.isClosed) _messages.add(msg);
  }

  void _error(String message) => _emit({'type': 'error', 'message': message});

  void _status(String status) =>
      _emit({'type': 'connection', 'status': status});

  void _receive(String topic, Map<String, dynamic> msg) {
    // Avisos gerais só valem depois que a sala aceitar este jogador.
    if (topic.endsWith('/player/$_id')) {
      _joined = true;
      _rejoinRetry?.cancel();
      _hostReturned();
    } else if (!_joined && msg['type'] != 'error') {
      return;
    }
    switch (msg['type']) {
      case 'host_lost':
        if ((msg['conn'] as int) < _hostConn) return;
        _status('host');
        _hostWait ??=
            Timer(_hostGrace, () => _error('O anfitrião saiu da sala.'));
      case 'host_back':
        _hostConn = msg['conn'] as int;
        _hostReturned();
        _rejoin();
      default:
        _joinTimeout?.cancel();
        if (msg['type'] == 'error') _hostWait?.cancel();
        _emit(msg);
    }
  }

  void _hostReturned() {
    if (_hostWait == null) return;
    _hostWait!.cancel();
    _hostWait = null;
    _status('ok');
  }

  Future<void> _reconnect() async {
    if (_closed || _reconnecting) return;
    if (!_joined) return _error('Conexão perdida.');
    _reconnecting = true;
    _status('offline');
    final mqtt = await _retry(_open, () => _closed);
    _reconnecting = false;
    if (_closed) return mqtt?.client.disconnect();
    if (mqtt == null) return _error('Conexão perdida.');
    _mqtt = mqtt;
    await Future<void>.delayed(const Duration(milliseconds: 800));
    _status('ok');
    _rejoin();
  }

  /// Avisa que voltou e insiste até o anfitrião responder.
  void _rejoin() {
    if (!_joined || _closed) return;
    void ask() => _publish({'type': 'rejoin', 'conn': _conn});
    _rejoinRetry?.cancel();
    var tries = 0;
    _rejoinRetry = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (++tries >= 5) timer.cancel();
      ask();
    });
    ask();
  }

  void _publish(Map<String, Object?> msg) =>
      _mqtt?.publish(_toHost, {'from': _id, ...msg});

  @override
  Stream<Map<String, dynamic>> get messages => _messages.stream;

  @override
  void send(Map<String, Object?> msg) =>
      msg['type'] == 'rejoin' ? _rejoin() : _publish(msg);

  @override
  Future<void> close() async {
    _closed = true;
    _joinTimeout?.cancel();
    _hostWait?.cancel();
    _rejoinRetry?.cancel();
    _publish({'type': 'leave'});
    _messages.close();
    _mqtt?.client.disconnect();
  }
}

/// Só para testes: derruba a conexão como se o celular tivesse suspendido.
final _hostDrops = Expando<void Function()>();
void debugDropPlayer(Session session) =>
    (session.link as _OnlinePlayer)._mqtt!.client.disconnect();
void debugDropHost(Session session) => _hostDrops[session]!();

Future<Session> joinOnline(String code, String name) async {
  final player = _OnlinePlayer();
  await player.connect(code.trim().toUpperCase(), name);
  return Session(link: player);
}

Future<Session> hostOnline(int rounds, String name) async {
  final code = _random(5);
  final base = '$_prefix/$code';
  _Mqtt? mqtt;
  var conn = 0;
  var closed = false;
  var reconnecting = false;
  final room = GameRoom(
    rounds: rounds,
    send: (id, msg) => mqtt?.publish('$base/player/$id', msg),
    broadcast: (msg) => mqtt?.publish('$base/all', msg),
  );
  late final Future<void> Function() reconnect;
  Future<_Mqtt> open() {
    final n = ++conn;
    return _Mqtt.open(
      willTopic: '$base/all',
      will: {'type': 'host_lost', 'conn': n},
      topics: ['$base/host'],
      onMessage: (_, msg) => room.onMessage('${msg['from']}', msg),
      onDisconnected: () => reconnect(),
    );
  }

  reconnect = () async {
    if (closed || reconnecting) return;
    reconnecting = true;
    final again = await _retry(open, () => closed);
    reconnecting = false;
    if (closed) return again?.client.disconnect();
    if (again == null) return;
    mqtt = again;
    await Future<void>.delayed(const Duration(milliseconds: 800));
    mqtt?.publish('$base/all', {'type': 'host_back', 'conn': conn});
  };

  mqtt = await open();
  final player = _OnlinePlayer();
  await player.connect(code, name);
  final session = Session(
    link: player,
    invite: 'Código da sala: $code',
    next: room.next,
    onClose: () async {
      closed = true;
      room.dispose();
      mqtt?.publish('$base/all',
          {'type': 'error', 'message': 'O anfitrião saiu da sala.'});
      mqtt?.client.disconnect();
    },
  );
  _hostDrops[session] = () => mqtt!.client.disconnect();
  return session;
}
