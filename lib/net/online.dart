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
    await client.connect().timeout(const Duration(seconds: 10));
    if (client.connectionStatus?.state != MqttConnectionState.connected) {
      throw Exception('sem conexão com o servidor');
    }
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

class _OnlinePlayer implements PlayerLink {
  final _messages = StreamController<Map<String, dynamic>>();
  final _id = _random(12);
  late final String _toHost;
  _Mqtt? _mqtt;
  Timer? _joinTimeout;

  Future<void> connect(String code, String name) async {
    final room = '$_prefix/$code';
    _toHost = '$room/host';
    var joined = false;
    _mqtt = await _Mqtt.open(
      willTopic: _toHost,
      will: {'from': _id, 'type': 'leave'},
      topics: ['$room/player/$_id', '$room/all'],
      onMessage: (topic, msg) {
        // Avisos gerais só valem depois que a sala aceitar este jogador.
        if (topic.endsWith('/player/$_id')) {
          joined = true;
        } else if (!joined && msg['type'] != 'error') {
          return;
        }
        _joinTimeout?.cancel();
        if (!_messages.isClosed) _messages.add(msg);
      },
    );
    // Dá tempo de a inscrição valer antes de pedir para entrar.
    await Future<void>.delayed(const Duration(milliseconds: 800));
    send({'type': 'join', 'name': name});
    _joinTimeout = Timer(const Duration(seconds: 8), () {
      if (!_messages.isClosed) {
        _messages.add({'type': 'error', 'message': 'Sala não encontrada.'});
      }
    });
    _mqtt!.client.onDisconnected = () {
      if (!_messages.isClosed) {
        _messages.add({'type': 'error', 'message': 'Conexão perdida.'});
      }
    };
  }

  @override
  Stream<Map<String, dynamic>> get messages => _messages.stream;

  @override
  void send(Map<String, Object?> msg) =>
      _mqtt?.publish(_toHost, {'from': _id, ...msg});

  @override
  Future<void> close() async {
    _joinTimeout?.cancel();
    send({'type': 'leave'});
    _messages.close();
    _mqtt?.client.disconnect();
  }
}

Future<Session> joinOnline(String code, String name) async {
  final player = _OnlinePlayer();
  await player.connect(code.trim().toUpperCase(), name);
  return Session(link: player);
}

Future<Session> hostOnline(int rounds, String name) async {
  final code = _random(5);
  final base = '$_prefix/$code';
  late final _Mqtt mqtt;
  final room = GameRoom(
    rounds: rounds,
    send: (id, msg) => mqtt.publish('$base/player/$id', msg),
    broadcast: (msg) => mqtt.publish('$base/all', msg),
  );
  const closed = {'type': 'error', 'message': 'O anfitrião saiu da sala.'};
  mqtt = await _Mqtt.open(
    willTopic: '$base/all',
    will: closed,
    topics: ['$base/host'],
    onMessage: (_, msg) => room.onMessage('${msg['from']}', msg),
  );
  final player = _OnlinePlayer();
  await player.connect(code, name);
  return Session(
    link: player,
    invite: 'Código da sala: $code',
    next: room.next,
    onClose: () async {
      room.dispose();
      mqtt.publish('$base/all', closed);
      mqtt.client.disconnect();
    },
  );
}
