import 'link.dart';

/// Navegador não abre servidor nem socket TCP.
const bool lanSupported = false;

Future<Session> joinLan(String host, String name) =>
    throw UnsupportedError('Rede local indisponível na web.');

Future<Session> hostLan(int rounds, String name) =>
    throw UnsupportedError('Rede local indisponível na web.');
