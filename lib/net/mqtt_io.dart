import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

MqttClient createMqtt(String url, int port, String id) =>
    MqttServerClient.withPort(url, id, port)..useWebSocket = true;
