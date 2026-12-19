import 'dart:convert';

/// Da dove il widget della schermata home prende le copertine.
enum WidgetSource {
  tutta('tutta', 'Tutta la libreria', 'Una copertina a caso fra tutti i giochi che ne hanno una'),
  singolo('singolo', 'Un gioco solo', 'Sempre la stessa copertina'),
  scelti('scelti', 'Giochi scelti', 'Una copertina a caso, solo fra i giochi che scegli tu');

  const WidgetSource(this.value, this.label, this.description);

  /// Valore salvato nelle impostazioni: non va cambiato, o chi aggiorna perde la scelta.
  final String value;
  final String label;
  final String description;

  static WidgetSource fromValue(Object? value) =>
      values.firstWhere((WidgetSource s) => s.value == value, orElse: () => WidgetSource.tutta);
}

/// Configurazione del widget con la copertina, salvata nella tabella `settings`
/// (così viaggia nel backup) e passata al lato Android a ogni modifica.
class WidgetConfig {
  const WidgetConfig({
    this.source = WidgetSource.tutta,
    this.intervalHours = 1,
    this.singleGameId,
    this.gameIds = const <int>[],
  });

  /// Android sveglia i widget al massimo una volta ogni mezz'ora, e il nostro
  /// ogni ora: la cadenza va quindi a ore intere, da 1 a 24.
  static const int minHours = 1;
  static const int maxHours = 24;

  final WidgetSource source;

  /// Ogni quante ore cambia la copertina (non conta con [WidgetSource.singolo]).
  final int intervalHours;

  /// Il gioco di [WidgetSource.singolo].
  final int? singleGameId;

  /// I giochi di [WidgetSource.scelti]. Restano ricordati anche passando a
  /// un'altra fonte, così tornando indietro non si perde la scelta.
  final List<int> gameIds;

  /// I giochi fra cui il widget pesca. Vuoto significa tutta la libreria: è
  /// anche il ripiego quando la scelta è vuota o i giochi non ci sono più.
  List<int> get effectiveGameIds => switch (source) {
    WidgetSource.tutta => const <int>[],
    WidgetSource.singolo => <int>[?singleGameId],
    WidgetSource.scelti => gameIds,
  };

  WidgetConfig copyWith({WidgetSource? source, int? intervalHours, int? singleGameId, List<int>? gameIds}) {
    return WidgetConfig(
      source: source ?? this.source,
      intervalHours: intervalHours ?? this.intervalHours,
      singleGameId: singleGameId ?? this.singleGameId,
      gameIds: gameIds ?? this.gameIds,
    );
  }

  String encode() => jsonEncode(<String, Object?>{
    'source': source.value,
    'hours': intervalHours,
    'single': singleGameId,
    'games': gameIds,
  });

  /// Legge la configurazione salvata; un valore mancante o rovinato dà quella
  /// iniziale, che è il comportamento di sempre (tutta la libreria, ogni ora).
  static WidgetConfig decode(String? text) {
    if (text == null || text.isEmpty) return const WidgetConfig();
    try {
      final Object? data = jsonDecode(text);
      if (data is! Map<String, Object?>) return const WidgetConfig();
      final Object? hours = data['hours'];
      final Object? single = data['single'];
      final Object? games = data['games'];
      return WidgetConfig(
        source: WidgetSource.fromValue(data['source']),
        intervalHours: hours is int ? hours.clamp(minHours, maxHours) : 1,
        singleGameId: single is int ? single : null,
        gameIds: games is List ? <int>[for (final Object? id in games) if (id is int) id] : const <int>[],
      );
    } on FormatException {
      return const WidgetConfig();
    }
  }

  /// «Ogni ora», «Ogni 3 ore», «Una volta al giorno».
  static String intervalLabel(int hours) => switch (hours) {
    1 => 'Ogni ora',
    24 => 'Una volta al giorno',
    _ => 'Ogni $hours ore',
  };

  @override
  bool operator ==(Object other) =>
      other is WidgetConfig &&
      other.source == source &&
      other.intervalHours == intervalHours &&
      other.singleGameId == singleGameId &&
      _sameIds(other.gameIds, gameIds);

  @override
  int get hashCode => Object.hash(source, intervalHours, singleGameId, Object.hashAll(gameIds));

  static bool _sameIds(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
