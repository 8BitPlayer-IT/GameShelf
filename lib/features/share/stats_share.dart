import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../data/game_repository.dart';
import '../../data/stats_repository.dart';
import '../../domain/enums.dart';
import '../../ui/console_icons.dart';
import '../../ui/widgets.dart';
import 'share_kit.dart';
import 'share_pager.dart';

/// Cosa mostrare nelle immagini delle statistiche.
class StatsShareOptions {
  const StatsShareOptions({this.status = true, this.consoles = true, this.format = true});

  final bool status;
  final bool consoles;
  final bool format;

  StatsShareOptions copyWith({bool? status, bool? consoles, bool? format}) => StatsShareOptions(
    status: status ?? this.status,
    consoles: consoles ?? this.consoles,
    format: format ?? this.format,
  );
}

const Color _consoleBar = Color(0xFF9C95EA);
const Color _physicalBar = Color(0xFF5DCAA5);
const Color _digitalBar = Color(0xFFAFA9EC);

/// Apre la pagina «Condividi» delle statistiche.
Future<void> openStatsShare(BuildContext context, StatsSnapshot stats) {
  return Navigator.of(context).push<void>(skinnedRoute<void>((_) => StatsShareScreen(stats: stats)));
}

class StatsShareScreen extends ConsumerStatefulWidget {
  const StatsShareScreen({super.key, required this.stats});

  final StatsSnapshot stats;

  @override
  ConsumerState<StatsShareScreen> createState() => _StatsShareScreenState();
}

class _StatsShareScreenState extends ConsumerState<StatsShareScreen> {
  late final Future<List<ImageProvider>> _covers = _load();
  StatsShareOptions _options = const StatsShareOptions();

  /// Le copertine del mosaico: un giro a caso fra quelle della libreria.
  Future<List<ImageProvider>> _load() async {
    final List<GameChoice> games = await ref.read(gameRepositoryProvider).searchGamesWithCover('');
    final List<ImageProvider> covers = <ImageProvider>[
      for (final GameChoice g in games.toList()..shuffle())
        if (g.coverPath != null) ShareCoverArt.thumbOf(ref.read(coverServiceProvider).fileFor(g.coverPath!)),
    ].take(mosaicCells).toList();
    if (mounted) {
      for (final ImageProvider cover in covers) {
        await precacheImage(cover, context, onError: (_, _) {});
        if (!mounted) break;
      }
    }
    return covers;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ImageProvider>>(
      future: _covers,
      builder: (BuildContext context, AsyncSnapshot<List<ImageProvider>> snapshot) {
        final List<ImageProvider>? covers = snapshot.data;
        if (covers == null && !snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Condividi'), flexibleSpace: const SkinBarBackground()),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        return SharePager(
          title: 'Condividi',
          names: const <String>['Riepilogo', 'Mosaico'],
          fileName: 'gameshelf-statistiche',
          builder: (BuildContext context, int index) => index == 0
              ? StatsSummaryTemplate(stats: widget.stats, covers: covers ?? const <ImageProvider>[], options: _options)
              : StatsMosaicTemplate(stats: widget.stats, covers: covers ?? const <ImageProvider>[], options: _options),
          options: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: <Widget>[
              ShareToggle(
                label: 'Stati',
                icon: Icons.flag_outlined,
                value: _options.status,
                onChanged: (bool v) => setState(() => _options = _options.copyWith(status: v)),
              ),
              ShareToggle(
                label: 'Console',
                icon: Icons.videogame_asset_outlined,
                value: _options.consoles,
                onChanged: (bool v) => setState(() => _options = _options.copyWith(consoles: v)),
              ),
              ShareToggle(
                label: 'Formato',
                icon: Icons.album_outlined,
                value: _options.format,
                onChanged: (bool v) => setState(() => _options = _options.copyWith(format: v)),
              ),
            ],
          ),
        );
      },
    );
  }
}

String _games(int n) => n == 1 ? '1 gioco' : '$n giochi';
String _copies(int n) => n == 1 ? '1 copia' : '$n copie';

/// Quante copertine ha il mosaico sullo sfondo.
const int mosaicCells = _MosaicBackdrop.columns * _MosaicBackdrop.rows;

/// Riquadri più scuri del solito: nel Riepilogo c'è molto testo piccolo sul mosaico.
const Color _summaryBox = Color(0x99000000);

/// A · Riepilogo: totali, la torta degli stati come nella pagina Statistiche, prime
/// console e formato, in riquadri scuri sul mosaico delle copertine.
class StatsSummaryTemplate extends StatelessWidget {
  const StatsSummaryTemplate({super.key, required this.stats, required this.covers, required this.options});

  final StatsSnapshot stats;
  final List<ImageProvider> covers;
  final StatsShareOptions options;

  @override
  Widget build(BuildContext context) {
    final double? average = stats.averageRating;
    final List<CountEntry> consoles = stats.byConsole.take(4).toList();
    final int topConsole = consoles.isEmpty ? 1 : max(1, consoles.first.count);
    final int copies = stats.physicalCopies + stats.digitalCopies;
    final Color finishedColor = statusVisual(GameStatus.finito, Brightness.dark).color;

    final List<Widget> boxes = <Widget>[
      ShareBox(
        color: _summaryBox,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text('La mia libreria', style: TextStyle(color: shareCaption, fontSize: 14)),
            Text(_games(stats.games), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700, height: 1.15)),
            Text.rich(
              TextSpan(
                children: <InlineSpan>[
                  TextSpan(text: _copies(stats.copies)),
                  if (average != null) ...<InlineSpan>[
                    const TextSpan(text: ' · voto medio '),
                    TextSpan(
                      text: formatRating(average),
                      style: TextStyle(color: ratingColor(average, Brightness.dark), fontWeight: FontWeight.w700),
                    ),
                  ],
                ],
              ),
              style: const TextStyle(color: shareCaption, fontSize: 14),
            ),
          ],
        ),
      ),
      if (options.status)
        ShareBox(
          color: _summaryBox,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const _BoxTitle('Stato di completamento'),
              const SizedBox(height: 8),
              _StatusDonut(stats: stats),
              const SizedBox(height: 8),
              Text.rich(
                TextSpan(
                  children: <InlineSpan>[
                    TextSpan(
                      text: '${stats.completedPercent}%',
                      style: TextStyle(color: finishedColor, fontWeight: FontWeight.w700),
                    ),
                    TextSpan(text: stats.arcade > 0 ? ' finiti o completati, arcade esclusi' : ' finiti o completati'),
                  ],
                ),
                style: const TextStyle(color: shareCaption, fontSize: 13),
              ),
            ],
          ),
        ),
      if (options.consoles && consoles.isNotEmpty)
        ShareBox(
          color: _summaryBox,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const _BoxTitle('Console'),
              const SizedBox(height: 6),
              for (final CountEntry c in consoles)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: <Widget>[
                      ConsoleIcon(label: c.label, size: 19, color: Colors.white),
                      const SizedBox(width: 8),
                      SizedBox(width: 64, child: Text(c.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: (c.count / topConsole).clamp(0.04, 1.0),
                            child: Container(
                              height: 9,
                              decoration: BoxDecoration(color: _consoleBar, borderRadius: BorderRadius.circular(5)),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 36,
                        child: Text(
                          '${c.count}',
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      if (options.format && copies > 0)
        ShareBox(
          color: _summaryBox,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const _BoxTitle('Fisico e digitale'),
              const SizedBox(height: 8),
              _StackedBar(
                parts: <(int, Color)>[(stats.physicalCopies, _physicalBar), (stats.digitalCopies, _digitalBar)],
              ),
              const SizedBox(height: 7),
              Row(
                children: <Widget>[
                  Icon(formatIcon(CopyFormat.fisico), size: 17, color: _physicalBar),
                  const SizedBox(width: 5),
                  Expanded(child: Text('Fisici ${stats.physicalCopies}', maxLines: 1, overflow: TextOverflow.ellipsis)),
                  Icon(formatIcon(CopyFormat.digitale), size: 17, color: _digitalBar),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text('Digitali ${stats.digitalCopies}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ],
          ),
        ),
    ];

    return ShareCanvas(
      background: _MosaicBackdrop(covers: covers),
      // Con tutti i riquadri e nomi lunghi il contenuto si rimpicciolisce un poco
      // invece di uscire dalla tela.
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 6),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: shareCanvasSize.width - 40,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (int i = 0; i < boxes.length; i++) ...<Widget>[if (i > 0) const SizedBox(height: 10), boxes[i]],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Titolo piccolo di un riquadro.
class _BoxTitle extends StatelessWidget {
  const _BoxTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(color: shareCaption, fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0.3),
    );
  }
}

/// La torta degli stati, come nella pagina Statistiche: tutte le fette, il totale al
/// centro e accanto la legenda con numero e percentuale, nei colori del tema scuro.
class _StatusDonut extends StatelessWidget {
  const _StatusDonut({required this.stats});

  final StatsSnapshot stats;

  @override
  Widget build(BuildContext context) {
    final List<(String, int, Color)> slices = <(String, int, Color)>[
      for (final GameStatus s in GameStatus.values)
        if ((stats.byStatus[s] ?? 0) > 0)
          (statusVisual(s, Brightness.dark).label, stats.byStatus[s]!, statusVisual(s, Brightness.dark).color),
    ];
    final int total = slices.fold<int>(0, (int sum, (String, int, Color) s) => sum + s.$2);
    return Row(
      children: <Widget>[
        SizedBox(
          width: 120,
          height: 120,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 36,
                  startDegreeOffset: -90,
                  sections: <PieChartSectionData>[
                    if (total == 0)
                      PieChartSectionData(value: 1, color: const Color(0x33FFFFFF), radius: 22, showTitle: false),
                    for (final (String _, int count, Color color) in slices)
                      PieChartSectionData(value: count.toDouble(), color: color, radius: 22, showTitle: false),
                  ],
                ),
                // Nell'immagine niente animazione: la torta è subito intera.
                duration: Duration.zero,
              ),
              Text('$total', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            children: <Widget>[
              for (final (String label, int count, Color color) in slices)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2.5),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      Text('$count', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      SizedBox(
                        width: 38,
                        child: Text(
                          total == 0 ? '' : '${(count * 100 / total).round()}%',
                          textAlign: TextAlign.end,
                          style: const TextStyle(color: shareCaption, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Barra divisa in parti proporzionali; le parti a zero non si vedono.
class _StackedBar extends StatelessWidget {
  const _StackedBar({required this.parts});

  final List<(int, Color)> parts;

  @override
  Widget build(BuildContext context) {
    final List<(int, Color)> visible = <(int, Color)>[
      for (final (int, Color) part in parts)
        if (part.$1 > 0) part,
    ];
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 12,
        child: visible.isEmpty
            ? const ColoredBox(color: Color(0x33FFFFFF))
            : Row(
                children: <Widget>[
                  for (final (int count, Color color) in visible)
                    Expanded(
                      flex: count,
                      child: ColoredBox(color: color),
                    ),
                ],
              ),
      ),
    );
  }
}

/// Lo sfondo dei due modelli: le copertine della libreria inclinate, sotto un velo scuro.
class _MosaicBackdrop extends StatelessWidget {
  const _MosaicBackdrop({required this.covers});

  static const int columns = 4;
  static const int rows = 7;

  /// Colori al posto delle copertine, se la libreria non ne ha.
  static const List<Color> _fill = <Color>[
    Color(0xFF534AB7),
    Color(0xFF0F6E56),
    Color(0xFF993556),
    Color(0xFF185FA5),
    Color(0xFFBA7517),
    Color(0xFFA32D2D),
    Color(0xFF3B6D11),
  ];

  final List<ImageProvider> covers;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const ColoredBox(color: shareDark),
        OverflowBox(
          maxWidth: 500,
          maxHeight: 900,
          child: Transform.rotate(
            angle: -0.1,
            child: SizedBox(
              width: 500,
              height: 900,
              child: Column(
                children: <Widget>[
                  for (int r = 0; r < rows; r++)
                    Expanded(
                      child: Row(
                        children: <Widget>[
                          for (int c = 0; c < columns; c++)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.all(3),
                                child: ClipRRect(borderRadius: BorderRadius.circular(6), child: _tile(r * columns + c)),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const ColoredBox(color: Color(0x8C000000)),
      ],
    );
  }

  Widget _tile(int index) {
    if (covers.isEmpty) return ColoredBox(color: _fill[index % _fill.length]);
    return Image(image: covers[index % covers.length], fit: BoxFit.cover, filterQuality: FilterQuality.medium);
  }
}

/// B · Mosaico: le copertine della libreria inclinate sullo sfondo e i numeri principali
/// in un riquadro al centro.
class StatsMosaicTemplate extends StatelessWidget {
  const StatsMosaicTemplate({super.key, required this.stats, required this.covers, required this.options});

  final StatsSnapshot stats;
  final List<ImageProvider> covers;
  final StatsShareOptions options;

  @override
  Widget build(BuildContext context) {
    final CountEntry? favourite = stats.byConsole.isEmpty ? null : stats.byConsole.first;
    final Color finishedColor = statusVisual(GameStatus.finito, Brightness.dark).color;
    return ShareCanvas(
      background: _MosaicBackdrop(covers: covers),
      child: Center(
        child: SizedBox(
          width: 236,
          child: ShareBox(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Text('La mia libreria', style: TextStyle(color: shareCaption, fontSize: 15)),
                Text('${stats.games}', style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w700, height: 1.1)),
                Text(stats.games == 1 ? 'gioco' : 'giochi', style: const TextStyle(fontSize: 17)),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: <Widget>[
                    if (options.status)
                      _Figure(value: '${stats.completedPercent}%', label: 'finiti', color: finishedColor),
                    _Figure(value: '${stats.copies}', label: stats.copies == 1 ? 'copia' : 'copie'),
                  ],
                ),
                if (options.consoles && favourite != null) ...<Widget>[
                  const SizedBox(height: 14),
                  const Divider(height: 1, color: Color(0x2EFFFFFF)),
                  const SizedBox(height: 10),
                  const Text('Console preferita', style: TextStyle(color: shareCaption, fontSize: 13)),
                  const SizedBox(height: 4),
                  ShareConsoleLabel(
                    label: favourite.label,
                    family: 'altro',
                    text: favourite.label,
                    size: 17,
                    weight: FontWeight.w700,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label, this.color = Colors.white});

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Text(
          value,
          style: TextStyle(color: color, fontSize: 24, fontWeight: FontWeight.w700),
        ),
        Text(label, style: const TextStyle(color: shareCaption, fontSize: 13)),
      ],
    );
  }
}
