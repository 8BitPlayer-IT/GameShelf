import 'package:flutter_test/flutter_test.dart';
import 'package:gameshelf/domain/screensaver_config.dart';

void main() {
  test('senza configurazione: tutta la libreria, 20 secondi, con titolo e orologio', () {
    for (final String? saved in <String?>[null, '', 'rotto', '[]', '{"seconds": "lento"}']) {
      final ScreensaverConfig config = ScreensaverConfig.decode(saved);
      expect(config, const ScreensaverConfig(), reason: 'valore salvato: $saved');
      expect(config.effectiveGameIds, isEmpty);
      expect(config.seconds, 20);
      expect(config.showInfo && config.showClock, isTrue);
      expect(config.dim, isFalse);
    }
  });

  test('si salva e si rilegge uguale', () {
    const ScreensaverConfig config = ScreensaverConfig(
      onlyChosen: true,
      gameIds: <int>[5, 2],
      seconds: 120,
      showInfo: false,
      showClock: false,
      dim: true,
    );
    expect(ScreensaverConfig.decode(config.encode()), config);
  });

  test('una durata fuori elenco torna a quella iniziale', () {
    expect(ScreensaverConfig.decode('{"seconds": 7}').seconds, 20);
    expect(ScreensaverConfig.decode('{"seconds": 300}').seconds, 300);
  });

  test('i giochi scelti contano solo con la scelta attiva, ma restano ricordati', () {
    const ScreensaverConfig scelti = ScreensaverConfig(onlyChosen: true, gameIds: <int>[5, 2]);
    expect(scelti.effectiveGameIds, <int>[5, 2]);
    final ScreensaverConfig tutti = scelti.copyWith(onlyChosen: false);
    expect(tutti.effectiveGameIds, isEmpty);
    expect(tutti.gameIds, <int>[5, 2]);
  });

  test('etichette delle durate', () {
    expect(ScreensaverConfig.durations.map(ScreensaverConfig.durationLabel), <String>[
      '10 s',
      '20 s',
      '30 s',
      '1 min',
      '2 min',
      '5 min',
    ]);
  });
}
