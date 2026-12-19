import 'dart:convert';

/// Configurazione del salvaschermo di Android con le copertine, salvata nella
/// tabella `settings` (così viaggia nel backup) e passata al lato Android a
/// ogni modifica, come quella del widget.
class ScreensaverConfig {
  const ScreensaverConfig({
    this.onlyChosen = false,
    this.gameIds = const <int>[],
    this.seconds = 20,
    this.showInfo = true,
    this.showClock = true,
    this.dim = false,
  });

  /// Quanto resta ogni copertina, fra cui scegliere.
  static const List<int> durations = <int>[10, 20, 30, 60, 120, 300];

  /// `false`: tutta la libreria; `true`: solo [gameIds].
  final bool onlyChosen;

  /// I giochi scelti. Restano ricordati anche tornando a tutta la libreria.
  final List<int> gameIds;

  /// Secondi per copertina: sempre uno di [durations].
  final int seconds;

  /// Titolo e anno di uscita sotto la copertina.
  final bool showInfo;
  final bool showClock;

  /// Schermo meno luminoso: per la notte, sul comodino.
  final bool dim;

  /// I giochi fra cui pescare; vuoto significa tutta la libreria, ed è anche
  /// il ripiego quando la scelta è vuota.
  List<int> get effectiveGameIds => onlyChosen ? gameIds : const <int>[];

  ScreensaverConfig copyWith({
    bool? onlyChosen,
    List<int>? gameIds,
    int? seconds,
    bool? showInfo,
    bool? showClock,
    bool? dim,
  }) {
    return ScreensaverConfig(
      onlyChosen: onlyChosen ?? this.onlyChosen,
      gameIds: gameIds ?? this.gameIds,
      seconds: seconds ?? this.seconds,
      showInfo: showInfo ?? this.showInfo,
      showClock: showClock ?? this.showClock,
      dim: dim ?? this.dim,
    );
  }

  String encode() => jsonEncode(<String, Object>{
    'chosen': onlyChosen,
    'games': gameIds,
    'seconds': seconds,
    'info': showInfo,
    'clock': showClock,
    'dim': dim,
  });

  /// Legge la configurazione salvata; un valore mancante o rovinato dà quella iniziale.
  static ScreensaverConfig decode(String? text) {
    if (text == null || text.isEmpty) return const ScreensaverConfig();
    try {
      final Object? data = jsonDecode(text);
      if (data is! Map<String, Object?>) return const ScreensaverConfig();
      const ScreensaverConfig defaults = ScreensaverConfig();
      bool flag(String key, bool fallback) => switch (data[key]) {
        final bool value => value,
        _ => fallback,
      };
      final Object? seconds = data['seconds'];
      final Object? games = data['games'];
      return ScreensaverConfig(
        onlyChosen: flag('chosen', defaults.onlyChosen),
        gameIds: games is List ? <int>[for (final Object? id in games) if (id is int) id] : const <int>[],
        // Una durata che non è fra quelle proposte torna a quella iniziale.
        seconds: seconds is int && durations.contains(seconds) ? seconds : defaults.seconds,
        showInfo: flag('info', defaults.showInfo),
        showClock: flag('clock', defaults.showClock),
        dim: flag('dim', defaults.dim),
      );
    } on FormatException {
      return const ScreensaverConfig();
    }
  }

  /// «10 s», «1 min».
  static String durationLabel(int seconds) => seconds < 60 ? '$seconds s' : '${seconds ~/ 60} min';

  @override
  bool operator ==(Object other) =>
      other is ScreensaverConfig &&
      other.onlyChosen == onlyChosen &&
      other.seconds == seconds &&
      other.showInfo == showInfo &&
      other.showClock == showClock &&
      other.dim == dim &&
      other.gameIds.length == gameIds.length &&
      <int>[for (int i = 0; i < gameIds.length; i++) if (other.gameIds[i] != gameIds[i]) i].isEmpty;

  @override
  int get hashCode => Object.hash(onlyChosen, seconds, showInfo, showClock, dim, Object.hashAll(gameIds));
}
