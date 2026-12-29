import 'dart:async';

/// Lado do jogador em qualquer transporte (online, rede local, Bluetooth).
abstract class PlayerLink {
  Stream<Map<String, dynamic>> get messages;
  void send(Map<String, Object?> msg);
  Future<void> close();
}

/// Uma sessão pronta: o link do jogador e, para o anfitrião, o controle da sala.
class Session {
  Session({required this.link, this.invite, this.next, this.onClose});

  final PlayerLink link;

  /// Texto mostrado ao anfitrião para chamar os outros (código ou IP).
  final String? invite;
  final void Function()? next;
  final Future<void> Function()? onClose;

  bool get isHost => next != null;

  Future<void> close() async {
    await link.close();
    await onClose?.call();
  }
}

/// Espera a resposta da sala antes de sair da tela inicial. Devolve a sessão
/// (sem perder mensagens) e a primeira resposta, que pode ser um erro.
Future<(Session, Map<String, dynamic>)> waitEntry(Session session,
    {Duration timeout = const Duration(seconds: 12)}) async {
  final first = Completer<Map<String, dynamic>>();
  final link = _Relay(session.link, (msg) {
    if (!first.isCompleted) first.complete(msg);
  });
  final wrapped = Session(
    link: link,
    invite: session.invite,
    next: session.next,
    onClose: session.onClose,
  );
  final answer = await first.future.timeout(timeout,
      onTimeout: () => {'type': 'error', 'message': 'A sala não respondeu.'});
  return (wrapped, answer);
}

/// Repassa as mensagens, guardando-as até a tela do jogo começar a ouvir.
class _Relay implements PlayerLink {
  _Relay(this._inner, void Function(Map<String, dynamic>) peek) {
    _sub = _inner.messages.listen((msg) {
      peek(msg);
      _messages.add(msg);
    });
  }

  final PlayerLink _inner;
  final _messages = StreamController<Map<String, dynamic>>();
  late final StreamSubscription<Map<String, dynamic>> _sub;

  @override
  Stream<Map<String, dynamic>> get messages => _messages.stream;

  @override
  void send(Map<String, Object?> msg) => _inner.send(msg);

  @override
  Future<void> close() async {
    await _sub.cancel();
    // Sem await: um stream que ninguém ouviu nunca termina de fechar.
    _messages.close();
    await _inner.close();
  }
}
