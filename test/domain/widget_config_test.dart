import 'package:flutter_test/flutter_test.dart';
import 'package:gameshelf/domain/widget_config.dart';

void main() {
  test('senza configurazione è il widget di sempre: tutta la libreria, ogni ora', () {
    for (final String? saved in <String?>[null, '', 'non è json', '[1, 2]', '{"source": 3}']) {
      final WidgetConfig config = WidgetConfig.decode(saved);
      expect(config.source, WidgetSource.tutta, reason: 'valore salvato: $saved');
      expect(config.intervalHours, 1);
      expect(config.effectiveGameIds, isEmpty, reason: 'vuoto = tutta la libreria');
    }
  });

  test('si salva e si rilegge uguale', () {
    const WidgetConfig config = WidgetConfig(
      source: WidgetSource.scelti,
      intervalHours: 6,
      singleGameId: 4,
      gameIds: <int>[7, 3, 12],
    );
    expect(WidgetConfig.decode(config.encode()), config);
  });

  test('la cadenza resta fra 1 e 24 ore anche se il valore salvato è fuori', () {
    expect(WidgetConfig.decode('{"hours": 0}').intervalHours, 1);
    expect(WidgetConfig.decode('{"hours": 99}').intervalHours, 24);
    expect(WidgetConfig.decode('{"hours": "3"}').intervalHours, 1, reason: 'un testo non è un numero');
  });

  test('i giochi passati al widget dipendono dalla fonte', () {
    const WidgetConfig config = WidgetConfig(singleGameId: 4, gameIds: <int>[7, 3]);
    expect(config.effectiveGameIds, isEmpty);
    expect(config.copyWith(source: WidgetSource.singolo).effectiveGameIds, <int>[4]);
    expect(config.copyWith(source: WidgetSource.scelti).effectiveGameIds, <int>[7, 3]);
    expect(
      const WidgetConfig(source: WidgetSource.singolo).effectiveGameIds,
      isEmpty,
      reason: 'un gioco solo, ma non ancora scelto: tutta la libreria',
    );
  });

  test('cambiare fonte non fa perdere le altre scelte', () {
    const WidgetConfig scelti = WidgetConfig(source: WidgetSource.scelti, singleGameId: 4, gameIds: <int>[7, 3]);
    final WidgetConfig ritorno = WidgetConfig.decode(scelti.copyWith(source: WidgetSource.tutta).encode())
        .copyWith(source: WidgetSource.scelti);
    expect(ritorno.gameIds, <int>[7, 3]);
    expect(ritorno.singleGameId, 4);
  });

  test('il valore salvato della fonte non cambia con l\'etichetta', () {
    // Sono i valori scritti nella tabella settings: cambiarli farebbe perdere la scelta.
    expect(WidgetSource.values.map((WidgetSource s) => s.value), <String>['tutta', 'singolo', 'scelti']);
  });

  test('etichette della cadenza', () {
    expect(WidgetConfig.intervalLabel(1), 'Ogni ora');
    expect(WidgetConfig.intervalLabel(5), 'Ogni 5 ore');
    expect(WidgetConfig.intervalLabel(24), 'Una volta al giorno');
  });
}
