// Condivisione: i dati del gioco, i cinque modelli e la pagina con le opzioni.
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gameshelf/app/theme.dart';
import 'package:gameshelf/data/game_repository.dart';
import 'package:gameshelf/data/stats_repository.dart';
import 'package:gameshelf/domain/enums.dart';
import 'package:gameshelf/features/share/game_share.dart';
import 'package:gameshelf/features/share/share_kit.dart';
import 'package:gameshelf/features/share/stats_share.dart';

const CopyView _ps4Digital = CopyView(
  consoleId: 1,
  consoleName: 'PlayStation 4',
  shortLabel: 'PS4',
  family: 'playstation',
  format: CopyFormat.digitale,
);
const CopyView _ps4Physical = CopyView(
  consoleId: 1,
  consoleName: 'PlayStation 4',
  shortLabel: 'PS4',
  family: 'playstation',
  format: CopyFormat.fisico,
);
const CopyView _snes = CopyView(
  consoleId: 2,
  consoleName: 'Super Nintendo',
  shortLabel: 'SNES',
  family: 'nintendo',
  format: CopyFormat.fisico,
);

const GameShareData _game = GameShareData(
  title: 'Marvel vs. Capcom 2',
  status: GameStatus.finito,
  year: 2000,
  maker: 'Capcom',
  series: 'Vs.',
  genres: <String>['Picchiaduro'],
  rating: 9,
  consoles: <ShareConsole>[
    ShareConsole(label: 'PS4', family: 'playstation', formats: <CopyFormat>{CopyFormat.digitale}),
  ],
);

final GameShareData _longGame = GameShareData(
  title: 'Un titolo lunghissimo, ' * 8,
  status: GameStatus.completato,
  year: 1999,
  maker: 'Uno sviluppatore dal nome molto, molto lungo',
  series: 'Una serie altrettanto lunga',
  genres: const <String>['Gioco di ruolo', 'Avventura', 'Azione'],
  rating: 10,
  consoles: const <ShareConsole>[
    ShareConsole(label: 'PS4', family: 'playstation', formats: <CopyFormat>{CopyFormat.fisico, CopyFormat.digitale}),
    ShareConsole(label: 'Switch', family: 'nintendo', formats: <CopyFormat>{CopyFormat.fisico}),
    ShareConsole(label: 'PC', family: 'pc', formats: <CopyFormat>{CopyFormat.digitale}),
    ShareConsole(label: 'SNES', family: 'nintendo', formats: <CopyFormat>{CopyFormat.fisico}),
  ],
);

StatsSnapshot _stats({int games = 248}) => StatsSnapshot(
  games: games,
  copies: 291,
  averageRating: 7.8,
  completed: 131,
  arcade: 12,
  unrated: 10,
  byStatus: <GameStatus, int>{
    GameStatus.backlog: 70,
    GameStatus.arcade: 12,
    GameStatus.abbandonato: 20,
    GameStatus.inCorso: 15,
    GameStatus.finito: 91,
    GameStatus.completato: 40,
  },
  byConsole: const <CountEntry>[
    CountEntry('Switch', 78),
    CountEntry('PS4', 55),
    CountEntry('SNES', 33),
    CountEntry('Una console dal nome lungo', 12),
    CountEntry('GB', 4),
  ],
  physicalCopies: 212,
  digitalCopies: 79,
  byGenre: const <CountEntry>[],
  byDecade: const <CountEntry>[],
  ratingTiers: const <int>[0, 0, 0, 0, 0, 0],
  topDevelopers: const <CountEntry>[],
  topPublishers: const <CountEntry>[],
  topSeries: const <CountEntry>[],
);

/// Una tela delle dimensioni vere, 360 × 640 punti.
Future<void> _pumpCanvas(WidgetTester tester, Widget template) async {
  tester.view.physicalSize = const Size(1080, 1920);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(AppSkin.originale),
      home: Material(child: Center(child: template)),
    ),
  );
  await tester.pump();
}

void main() {
  group('dati del gioco', () {
    test('ogni console una volta sola, con i formati uniti, raccolte comprese', () {
      final List<ShareConsole> consoles = ShareConsole.collect(
        copies: const <CopyView>[_ps4Digital, _snes],
        fromCollections: const <CopyView>[_ps4Physical],
      );
      expect(consoles.map((ShareConsole c) => c.text), <String>['PS4 · fisico e digitale', 'SNES · fisico']);
    });

    test('senza copie si mostrano le console di uscita, senza formato', () {
      final List<ShareConsole> consoles = ShareConsole.collect(
        copies: const <CopyView>[],
        platforms: const <ConsoleView>[
          ConsoleView(consoleId: 3, name: 'Arcade', shortLabel: 'Arcade', family: 'altro'),
        ],
      );
      expect(consoles.single.text, 'Arcade');
      expect(
        const GameShareData(title: 'X', status: GameStatus.backlog, consoles: <ShareConsole>[]).formatText,
        isNull,
      );
    });

    test('sottotitolo, formato e riga in fondo', () {
      expect(_game.subtitle, '2000 · Capcom');
      expect(_game.formatText, 'Digitale');
      expect(_game.footnote, 'Picchiaduro · Serie Vs.');
      expect(_longGame.formatText, 'Fisico e digitale');
      expect(const GameShareData(title: 'X', status: GameStatus.backlog).subtitle, '');
    });
  });

  group('modelli', () {
    const ShareCoverArt noCover = ShareCoverArt();
    const List<GameShareOptions> optionSets = <GameShareOptions>[
      GameShareOptions(),
      GameShareOptions(rating: false, status: false, console: false, background: ShareBackground.scuro),
      GameShareOptions(background: ShareBackground.colore),
    ];

    for (final (String name, Widget Function(GameShareData, GameShareOptions) build)
        in <(String, Widget Function(GameShareData, GameShareOptions))>[
          ('Copertina', (GameShareData d, GameShareOptions o) => GameCoverTemplate(data: d, art: noCover, options: o)),
          (
            'Cartuccia',
            (GameShareData d, GameShareOptions o) => GameCartridgeTemplate(data: d, art: noCover, options: o),
          ),
          ('Scheda', (GameShareData d, GameShareOptions o) => GameCardTemplate(data: d, art: noCover, options: o)),
        ]) {
      testWidgets('$name: niente esce dalla tela, nemmeno con un titolo lunghissimo', (WidgetTester tester) async {
        for (final GameShareData data in <GameShareData>[_game, _longGame]) {
          for (final GameShareOptions options in optionSets) {
            await _pumpCanvas(tester, build(data, options));
            expect(tester.takeException(), isNull, reason: '$name, ${data.title.length} caratteri');
            expect(find.text('GameShelf'), findsOneWidget, reason: 'la firma in fondo c\'è sempre');
          }
        }
      });
    }

    testWidgets('voto e stato hanno il colore della loro fascia e del loro stato', (WidgetTester tester) async {
      await _pumpCanvas(tester, const GameCoverTemplate(data: _game, art: noCover, options: GameShareOptions()));
      final Text rating = tester.widget<Text>(find.text('9,0'));
      expect(rating.style?.color, ratingColor(9, Brightness.dark));
      final Text status = tester.widget<Text>(find.text('Finito'));
      expect(status.style?.color, statusVisual(GameStatus.finito, Brightness.dark).color);

      // Sul cartellino chiaro i toni scuri.
      await _pumpCanvas(tester, const GameCardTemplate(data: _game, art: noCover, options: GameShareOptions()));
      expect(tester.widget<Text>(find.text('9,0')).style?.color, ratingColor(9, Brightness.light));
      expect(
        tester.widget<Text>(find.text('Finito')).style?.color,
        statusVisual(GameStatus.finito, Brightness.light).color,
      );
    });

    for (final StatsShareOptions options in const <StatsShareOptions>[
      StatsShareOptions(),
      StatsShareOptions(status: false, consoles: false, format: false),
    ]) {
      testWidgets('statistiche (stati ${options.status}): niente esce dalla tela', (WidgetTester tester) async {
        await _pumpCanvas(
          tester,
          StatsSummaryTemplate(stats: _stats(), covers: const <ImageProvider>[], options: options),
        );
        expect(tester.takeException(), isNull);
        await _pumpCanvas(
          tester,
          StatsMosaicTemplate(stats: _stats(), covers: const <ImageProvider>[], options: options),
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('il riepilogo ha la torta degli stati della pagina Statistiche, Arcade compreso', (
      WidgetTester tester,
    ) async {
      final StatsSnapshot stats = _stats();
      await _pumpCanvas(
        tester,
        StatsSummaryTemplate(stats: stats, covers: const <ImageProvider>[], options: const StatsShareOptions()),
      );
      // Una fetta per stato, nei colori del tema scuro e nell'ordine della pagina Statistiche.
      final PieChart pie = tester.widget<PieChart>(find.byType(PieChart));
      expect(pie.data.sections.map((PieChartSectionData s) => s.color), <Color>[
        for (final GameStatus s in GameStatus.values) statusVisual(s, Brightness.dark).color,
      ]);
      expect(pie.data.sections.map((PieChartSectionData s) => s.value), <double>[
        for (final GameStatus s in GameStatus.values) stats.byStatus[s]!.toDouble(),
      ]);
      // La legenda: nome, numero e percentuale di ogni stato.
      for (final GameStatus s in GameStatus.values) {
        expect(find.text(statusVisual(s, Brightness.dark).label), findsOneWidget, reason: s.name);
      }
      expect(find.text('Arcade'), findsOneWidget);
      expect(find.text('5%'), findsOneWidget, reason: '12 arcade su 248 giochi');
      // 131 finiti su 236 giochi che hanno un finale (248 meno 12 arcade).
      expect(find.text('56% finiti o completati, arcade esclusi', findRichText: true), findsOneWidget);
    });

    testWidgets('gli stati a zero non hanno fetta né riga di legenda', (WidgetTester tester) async {
      final StatsSnapshot base = _stats();
      final StatsSnapshot noArcade = StatsSnapshot(
        games: base.games - base.arcade,
        copies: base.copies,
        averageRating: base.averageRating,
        completed: base.completed,
        arcade: 0,
        unrated: base.unrated,
        byStatus: <GameStatus, int>{...base.byStatus, GameStatus.arcade: 0},
        byConsole: base.byConsole,
        physicalCopies: base.physicalCopies,
        digitalCopies: base.digitalCopies,
        byGenre: base.byGenre,
        byDecade: base.byDecade,
        ratingTiers: base.ratingTiers,
        topDevelopers: base.topDevelopers,
        topPublishers: base.topPublishers,
        topSeries: base.topSeries,
      );
      await _pumpCanvas(
        tester,
        StatsSummaryTemplate(stats: noArcade, covers: const <ImageProvider>[], options: const StatsShareOptions()),
      );
      expect(tester.widget<PieChart>(find.byType(PieChart)).data.sections, hasLength(5));
      expect(find.text('Arcade'), findsNothing);
      expect(find.text('finiti o completati', findRichText: true), findsNothing, reason: 'serve il numero davanti');
      expect(find.textContaining('arcade esclusi', findRichText: true), findsNothing);
    });
  });

  testWidgets('la pagina Condividi: scorrere cambia modello e le opzioni tolgono i dati', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(AppSkin.originale),
          home: const GameShareScreen(data: _game),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Copertina · scorri per gli altri modelli'), findsOneWidget);
    expect(find.text('9,0'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilterChip, 'Voto'));
    await tester.pumpAndSettle();
    expect(find.text('9,0'), findsNothing, reason: 'tolto il voto, non compare più');

    await tester.drag(find.byType(PageView), const Offset(-250, 0));
    await tester.pumpAndSettle();
    expect(find.text('Cartuccia · scorri per gli altri modelli'), findsOneWidget);
    expect(find.text('Condividi'), findsWidgets);
  });
}
