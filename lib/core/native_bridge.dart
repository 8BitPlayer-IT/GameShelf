import 'package:flutter/services.dart';

/// Canale verso il codice Android nativo (MainActivity.kt).
abstract final class NativeBridge {
  static const MethodChannel _channel = MethodChannel('gameshelf/native');

  /// Selettore di file di sistema che si apre nella cartella dell'ultima copertina
  /// scelta. Restituisce un JPEG nella cache, già ridimensionato a 1600 pixel sul
  /// lato lungo e con l'orientamento corretto, oppure `null` se l'utente annulla.
  static Future<String?> pickCoverImage() => _channel.invokeMethod<String>('pickCoverImage');

  /// Salva un file dove sceglie l'utente, copiandolo a blocchi: nessun limite di
  /// dimensione, a differenza del salvataggio offerto dai plugin Flutter.
  /// Restituisce l'indirizzo scelto, o `null` se l'utente annulla.
  static Future<String?> exportFile({required String path, required String fileName}) =>
      _channel.invokeMethod<String>('exportFile', <String, String>{'path': path, 'fileName': fileName});

  /// Apre un indirizzo con l'app di sistema che lo gestisce: un link di YouTube
  /// finisce nell'app di YouTube se c'è, altrimenti nel browser.
  ///
  /// Non è una chiamata di rete dell'app: l'indirizzo viene consegnato ad
  /// Android, che se ne occupa. È il motivo per cui GameShelf continua a non
  /// avere il permesso INTERNET.
  ///
  /// Restituisce `false` se non c'è niente che sappia aprire quell'indirizzo.
  static Future<bool> openLink(String url) async {
    try {
      return await _channel.invokeMethod<bool>('openLink', url) ?? false;
    } on MissingPluginException {
      // Nei test non c'è il lato Android.
      return false;
    }
  }

  /// Chiede ai widget della schermata home di rileggere la libreria.
  static Future<void> refreshWidgets() async {
    try {
      await _channel.invokeMethod<void>('refreshWidgets');
    } on MissingPluginException {
      // Nei test non c'è il lato Android.
    }
  }

  /// Passa al widget con la copertina la cadenza e i giochi fra cui pescare
  /// (vuoto = tutta la libreria), e lo ridisegna.
  ///
  /// Il widget non legge la configurazione dal database: su Android 11 e
  /// precedenti l'SQLite di sistema non sa aprire lo schema, e lì il widget
  /// ripiega sulle sole immagini. Le preferenze native funzionano ovunque.
  static Future<void> configureCoverWidget({required int intervalHours, required List<int> gameIds}) async {
    try {
      await _channel.invokeMethod<void>('configureCoverWidget', <String, Object>{
        'intervalHours': intervalHours,
        'gameIds': gameIds,
      });
    } on MissingPluginException {
      // Nei test non c'è il lato Android.
    }
  }

  /// Fa cambiare subito copertina al widget.
  static Future<void> rotateCoverWidget() async {
    try {
      await _channel.invokeMethod<void>('rotateCoverWidget');
    } on MissingPluginException {
      // Nei test non c'è il lato Android.
    }
  }

  /// Passa al salvaschermo di Android la sua configurazione (vedi
  /// `ScreensaverConfig`): letta dalle preferenze native, per lo stesso motivo
  /// del widget.
  static Future<void> configureScreensaver({
    required int seconds,
    required List<int> gameIds,
    required bool showInfo,
    required bool showClock,
    required bool dim,
  }) async {
    try {
      await _channel.invokeMethod<void>('configureScreensaver', <String, Object>{
        'seconds': seconds,
        'gameIds': gameIds,
        'showInfo': showInfo,
        'showClock': showClock,
        'dim': dim,
      });
    } on MissingPluginException {
      // Nei test non c'è il lato Android.
    }
  }

  /// Apre le impostazioni del salvaschermo di Android, dove lo si attiva e lo
  /// si prova. Restituisce `false` se il telefono non ne ha.
  static Future<bool> openScreensaverSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openScreensaverSettings') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Id del gioco da aprire se l'app è stata avviata toccando il widget.
  static Future<int?> takeLaunchGameId() async {
    try {
      return await _channel.invokeMethod<int>('takeLaunchGameId');
    } on MissingPluginException {
      return null;
    }
  }

  /// Pagina da aprire se l'app è stata avviata dalle impostazioni di Android
  /// (l'ingranaggio accanto al salvaschermo): oggi solo `screensaver`.
  static Future<String?> takeLaunchScreen() async {
    try {
      return await _channel.invokeMethod<String>('takeLaunchScreen');
    } on MissingPluginException {
      return null;
    }
  }

  /// Chiamate dal lato Android con l'app già aperta: il tocco sul widget apre
  /// la scheda di un gioco, l'ingranaggio del salvaschermo la sua pagina.
  static void onNativeCall({
    required void Function(int gameId) openGame,
    required void Function(String screen) openScreen,
  }) {
    _channel.setMethodCallHandler((MethodCall call) async {
      final Object? argument = call.arguments;
      if (call.method == 'openGame' && argument is int) openGame(argument);
      if (call.method == 'openScreen' && argument is String) openScreen(argument);
    });
  }
}
