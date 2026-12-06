/// Stato locale della pressione PTT e regole con cui gli eventi del relay lo
/// modificano.
///
/// Il relay tiene un talker per canale: gli eventi che riguardano un altro
/// canale non devono toccare la pressione o la trasmissione locale. La logica
/// vive qui, senza dipendenze dai plugin di piattaforma, così è verificabile
/// nei test.
class PttLocalState {
  const PttLocalState({
    this.pressed = false,
    this.transmitting = false,
    this.channelId,
    this.priority = false,
  });

  static const PttLocalState idle = PttLocalState();

  /// Tasto premuto: la trasmissione può non essere ancora stata concessa.
  final bool pressed;

  /// Il relay ha concesso la trasmissione a questa stazione.
  final bool transmitting;

  /// Canale della pressione o della trasmissione locale.
  final String? channelId;

  /// La pressione ha richiesto la priorità comandante.
  final bool priority;

  PttLocalState copyWith({
    bool? pressed,
    bool? transmitting,
    String? channelId,
    bool? priority,
  }) {
    return PttLocalState(
      pressed: pressed ?? this.pressed,
      transmitting: transmitting ?? this.transmitting,
      channelId: channelId ?? this.channelId,
      priority: priority ?? this.priority,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is PttLocalState &&
        other.pressed == pressed &&
        other.transmitting == transmitting &&
        other.channelId == channelId &&
        other.priority == priority;
  }

  @override
  int get hashCode => Object.hash(pressed, transmitting, channelId, priority);

  @override
  String toString() =>
      'PttLocalState(pressed: $pressed, transmitting: $transmitting, channelId: $channelId, priority: $priority)';
}

/// Effetto di un evento `ptt_start`/`ptt_end` sulla stazione locale.
class PttEventOutcome {
  const PttEventOutcome({
    required this.local,
    this.relevant = true,
    this.stopCapture = false,
    this.sendEndFor,
  });

  /// Stato locale dopo l'evento.
  final PttLocalState local;

  /// `false` quando l'evento riguarda un altro canale: nulla è cambiato.
  final bool relevant;

  /// Fermare la cattura audio locale.
  final bool stopCapture;

  /// Inviare `ptt_end` per questo canale: il relay ci considera in
  /// trasmissione senza una pressione coerente.
  final String? sendEndFor;
}

/// Applica un `ptt_start` del relay.
///
/// Il canale locale è quello su cui si sta premendo, altrimenti quello attivo:
/// un talker che parte su un altro canale non deve annullare la pressione.
PttEventOutcome applyPttStart({
  required PttLocalState local,
  required String? myDeviceId,
  required String? activeChannelId,
  required String? eventChannelId,
  required String? talkerDeviceId,
}) {
  final mine = talkerDeviceId != null && talkerDeviceId == myDeviceId;
  final targetChannelId = local.channelId ?? activeChannelId;
  final concernsLocal = eventChannelId != null && eventChannelId == targetChannelId;

  if (mine) {
    // Il relay dice che stiamo trasmettendo: se non corrisponde a una
    // pressione su questo canale, chiudiamo subito la trasmissione.
    if (!local.pressed || local.channelId != eventChannelId) {
      return PttEventOutcome(
        local: PttLocalState.idle,
        stopCapture: true,
        sendEndFor: eventChannelId,
      );
    }
    return PttEventOutcome(
      local: local.copyWith(transmitting: true, channelId: eventChannelId),
    );
  }

  if (!concernsLocal) {
    // Talker su un altro canale: la stazione locale resta com'è.
    return PttEventOutcome(local: local, relevant: false);
  }

  // Un altro dispositivo occupa il nostro canale: la pressione decade.
  return PttEventOutcome(
    local: PttLocalState.idle,
    stopCapture: local.transmitting,
  );
}

/// Applica un `ptt_end` del relay.
///
/// Solo la fine della nostra trasmissione o di quella sul canale locale può
/// azzerare la pressione: la fine di una trasmissione su un altro canale non
/// deve cancellare la pressione in corso.
PttEventOutcome applyPttEnd({
  required PttLocalState local,
  required String? myDeviceId,
  required String? activeChannelId,
  required String? eventChannelId,
  required String? eventDeviceId,
}) {
  final mine = eventDeviceId != null && eventDeviceId == myDeviceId;
  final targetChannelId = local.channelId ?? activeChannelId;
  final concernsLocal = mine || (eventChannelId != null && eventChannelId == targetChannelId);

  if (!concernsLocal) {
    return PttEventOutcome(local: local, relevant: false);
  }

  return PttEventOutcome(
    local: PttLocalState.idle,
    stopCapture: mine || (eventChannelId == local.channelId && local.transmitting),
  );
}
