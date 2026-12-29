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
