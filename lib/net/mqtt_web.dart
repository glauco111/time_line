import 'package:mqtt_client/mqtt_browser_client.dart';
import 'package:mqtt_client/mqtt_client.dart';

MqttClient createMqtt(String url, int port, String id) =>
    MqttBrowserClient.withPort(url, id, port);
