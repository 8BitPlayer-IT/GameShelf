import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../data/game_repository.dart';
import '../../domain/enums.dart';
import '../../domain/normalizer.dart';
import '../../ui/console_icons.dart';
import '../../ui/widgets.dart';
import 'share_kit.dart';
import 'share_pager.dart';

/// Una console da mostrare nell'immagine, con i formati delle copie possedute.
class ShareConsole {
  const ShareConsole({required this.label, required this.family, this.formats = const <CopyFormat>{}});

  final String label;
  final String family;
  final Set<CopyFormat> formats;

  /// «PS4 · digitale», «SNES · fisico e digitale», o solo «PS4» per una console di uscita.
  String get text => switch (formats.length) {
    0 => label,
    1 => '$label · ${formatLabel(formats.first).toLowerCase()}',
    _ => '$label · fisico e digitale',
  };

  /// Le console delle copie (anche quelle delle raccolte che contengono il gioco), una
  /// volta sola ciascuna e con i formati uniti; se non ce n'è nessuna, quelle di uscita.
  static List<ShareConsole> collect({
    required List<CopyView> copies,
    List<CopyView> fromCollections = const <CopyView>[],
    List<ConsoleView> platforms = const <ConsoleView>[],
  }) {
    final Map<int, ({String label, String family, Set<CopyFormat> formats})> owned =
        <int, ({String label, String family, Set<CopyFormat> formats})>{};
    for (final CopyView c in <CopyView>[...copies, ...fromCollections]) {
      owned
          .putIfAbsent(c.consoleId, () => (label: c.shortLabel, family: c.family, formats: <CopyFormat>{}))
          .formats
          .add(c.format);
    }
    if (owned.isNotEmpty) {
      return <ShareConsole>[
        for (final ({String label, String family, Set<CopyFormat> formats}) c in owned.values)
          ShareConsole(label: c.label, family: c.family, formats: c.formats),
      ];
    }
    return <ShareConsole>[for (final ConsoleView p in platforms) ShareConsole(label: p.shortLabel, family: p.family)];
  }
}

/// Quello che le immagini di un gioco mostrano.
class GameShareData {
  const GameShareData({
    required this.title,
    required this.status,
    this.year,
    this.maker,
    this.series,
    this.genres = const <String>[],
    this.rating,
    this.consoles = const <ShareConsole>[],
    this.coverPath,
  });

  factory GameShareData.from(GameDetails d) => GameShareData(
    title: d.game.title,
    status: d.status,
    year: d.game.releaseYear,
    maker: d.developerName ?? d.publisherName,
    series: d.seriesName,
    genres: d.genres,
    rating: d.displayRating,
    consoles: ShareConsole.collect(
      copies: d.copies,
      fromCollections: <CopyView>[for (final MembershipView m in d.memberships) ...m.copies],
      platforms: d.platforms,
    ),
    coverPath: d.game.coverPath,
  );

  final String title;
  final GameStatus status;
  final int? year;

  /// Sviluppatore, o in mancanza l'editore.
  final String? maker;
  final String? series;
  final List<String> genres;
  final double? rating;
  final List<ShareConsole> consoles;
  final String? coverPath;

  /// «2000 · Capcom».
  String get subtitle => <String>[if (year != null) '$year', ?maker].join(' · ');

  /// «Fisico», «Digitale» o «Fisico e digitale»; `null` senza copie.
  String? get formatText {
    final Set<CopyFormat> all = <CopyFormat>{for (final ShareConsole c in consoles) ...c.formats};
    if (all.isEmpty) return null;
    return all.length > 1 ? 'Fisico e digitale' : formatLabel(all.first);
  }

  /// «Picchiaduro · Serie Street Fighter».
  String get footnote => <String>[...genres.take(2), if (series != null) 'Serie $series'].join(' · ');
}

/// Cosa mostrare: le scelte sotto l'anteprima.
class GameShareOptions {
  const GameShareOptions({
    this.rating = true,
    this.status = true,
    this.console = true,
    this.background = ShareBackground.copertina,
  });

  final bool rating;
  final bool status;
  final bool console;
  final ShareBackground background;

  GameShareOptions copyWith({bool? rating, bool? status, bool? console, ShareBackground? background}) =>
      GameShareOptions(
        rating: rating ?? this.rating,
        status: status ?? this.status,
        console: console ?? this.console,
        background: background ?? this.background,
      );
}

/// Apre la pagina «Condividi» di un gioco.
Future<void> openGameShare(BuildContext context, GameDetails details) {
  return Navigator.of(context)
      .push<void>(skinnedRoute<void>((_) => GameShareScreen(data: GameShareData.from(details))));
}

class GameShareScreen extends ConsumerStatefulWidget {
  const GameShareScreen({super.key, required this.data});

  final GameShareData data;

  @override
  ConsumerState<GameShareScreen> createState() => _GameShareScreenState();
}

class _GameShareScreenState extends ConsumerState<GameShareScreen> {
  late final Future<ShareCoverArt> _art = _load();
  GameShareOptions _options = const GameShareOptions();

  Future<ShareCoverArt> _load() async {
    final String? path = widget.data.coverPath;
    final File? file = path == null ? null : ref.read(coverServiceProvider).fileFor(path);
    final ShareCoverArt art = await ShareCoverArt.load(file);
    if (mounted) await art.precache(context);
    return art;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ShareCoverArt>(
      future: _art,
      builder: (BuildContext context, AsyncSnapshot<ShareCoverArt> snapshot) {
        final ShareCoverArt? art = snapshot.data;
        if (art == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Condividi'), flexibleSpace: const SkinBarBackground()),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        final GameShareData data = widget.data;
        final String slug = normalize(data.title).replaceAll(' ', '-').replaceAll(RegExp('[^a-z0-9-]'), '');
        return SharePager(
          title: 'Condividi',
          names: const <String>['Copertina', 'Cartuccia', 'Scheda'],
          fileName: 'gameshelf-${slug.isEmpty ? 'gioco' : slug.substring(0, slug.length.clamp(0, 40))}',
          builder: (BuildContext context, int index) => switch (index) {
            0 => GameCoverTemplate(data: data, art: art, options: _options),
            1 => GameCartridgeTemplate(data: data, art: art, options: _options),
            _ => GameCardTemplate(data: data, art: art, options: _options),
          },
          options: Column(
            children: <Widget>[
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: <Widget>[
                  ShareToggle(
                    label: 'Voto',
                    icon: Icons.star_outline,
                    value: _options.rating,
                    onChanged: (bool v) => setState(() => _options = _options.copyWith(rating: v)),
                  ),
                  ShareToggle(
                    label: 'Stato',
                    icon: Icons.flag_outlined,
                    value: _options.status,
                    onChanged: (bool v) => setState(() => _options = _options.copyWith(status: v)),
                  ),
                  ShareToggle(
                    label: 'Console',
                    icon: Icons.videogame_asset_outlined,
                    value: _options.console,
                    onChanged: (bool v) => setState(() => _options = _options.copyWith(console: v)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SegmentedButton<ShareBackground>(
                showSelectedIcon: false,
                segments: <ButtonSegment<ShareBackground>>[
                  for (final ShareBackground b in ShareBackground.values)
                    ButtonSegment<ShareBackground>(value: b, label: Text(b.label)),
                ],
                selected: <ShareBackground>{_options.background},
                onSelectionChanged: (Set<ShareBackground> s) =>
                    setState(() => _options = _options.copyWith(background: s.first)),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Il voto nel colore della sua fascia, con la stella.
class _Rating extends StatelessWidget {
  const _Rating({required this.value, required this.brightness, this.size = 30, this.caption});

  final double value;
  final Brightness brightness;
  final double size;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final Color color = ratingColor(value, brightness);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Icon(Icons.star_rounded, color: color, size: size * 0.8),
        const SizedBox(width: 4),
        Text(
          formatRating(value),
          style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.w700, height: 1.1),
        ),
        if (caption != null) ...<Widget>[
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              caption!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: shareCaption, fontSize: 13),
            ),
          ),
        ],
      ],
    );
  }
}

/// Lo stato nel suo colore, con la sua icona.
class _Status extends StatelessWidget {
  const _Status({required this.status, required this.brightness, this.size = 14});

  final GameStatus status;
  final Brightness brightness;
  final double size;

  @override
  Widget build(BuildContext context) {
    final StatusVisual visual = statusVisual(status, brightness);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(visual.icon, color: visual.color, size: size + 3),
        SizedBox(width: size * 0.35),
        Flexible(
          child: Text(
            visual.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: visual.color, fontSize: size, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

/// A · Copertina: sfondo con la copertina sfocata, la copertina con le sue proporzioni,
/// titolo in un riquadro e voto, stato e console in un altro.
class GameCoverTemplate extends StatelessWidget {
  const GameCoverTemplate({super.key, required this.data, required this.art, required this.options});

  final GameShareData data;
  final ShareCoverArt art;
  final GameShareOptions options;

  @override
  Widget build(BuildContext context) {
    final double? rating = options.rating ? data.rating : null;
    final List<Widget> pills = <Widget>[
      if (options.status)
        SharePill(
          leading: Icon(
            statusVisual(data.status, Brightness.dark).icon,
            size: 16,
            color: statusVisual(data.status, Brightness.dark).color,
          ),
          text: statusVisual(data.status, Brightness.dark).label,
          color: statusVisual(data.status, Brightness.dark).color,
        ),
      if (options.console) ...<Widget>[
        for (final ShareConsole c in data.consoles.take(2))
          SharePill(
            leading: ConsoleIcon(label: c.label, family: c.family, size: 16, color: Colors.white),
            text: c.text,
          ),
        if (data.consoles.length > 2)
          SharePill(
            leading: const Icon(Icons.add, size: 14, color: Colors.white),
            text: '${data.consoles.length - 2}',
          ),
      ],
    ];
    return ShareCanvas(
      background: ShareBackdrop(background: options.background, art: art),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(26, 36, 26, 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 236, maxHeight: 320),
                child: AspectRatio(
                  aspectRatio: art.aspect,
                  child: ShareCover(art: art, title: data.title),
                ),
              ),
            ),
            const SizedBox(height: 16),
            ShareBox(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    data.title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
                  ),
                  if (data.subtitle.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        data.subtitle,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: shareCaption, fontSize: 14),
                      ),
                    ),
                ],
              ),
            ),
            if (rating != null || pills.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              ShareBox(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (rating != null) _Rating(value: rating, brightness: Brightness.dark, caption: 'il mio voto'),
                    if (rating != null && pills.isNotEmpty) const SizedBox(height: 8),
                    if (pills.isNotEmpty)
                      Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: pills),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// B · Cartuccia: la copertina diventa l'etichetta di una cartuccia.
class GameCartridgeTemplate extends StatelessWidget {
  const GameCartridgeTemplate({super.key, required this.data, required this.art, required this.options});

  final GameShareData data;
  final ShareCoverArt art;
  final GameShareOptions options;

  @override
  Widget build(BuildContext context) {
    final double? rating = options.rating ? data.rating : null;
    final ShareConsole? console = options.console && data.consoles.isNotEmpty ? data.consoles.first : null;
    final String labelLine = <String>[?console?.label, if (data.year != null) '${data.year}'].join(' · ');
    return ShareCanvas(
      background: ShareBackdrop(background: options.background, art: art),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          SizedBox(
            width: 250,
            height: 340,
            child: ClipPath(
              clipper: _CartridgeClipper(),
              child: ColoredBox(
                color: const Color(0xFF5A5A62),
                child: Stack(
                  children: <Widget>[
                    // Le scanalature in alto, dove si afferra la cartuccia.
                    Positioned(
                      left: 24,
                      right: 54,
                      top: 13,
                      child: Column(
                        children: <Widget>[
                          for (int i = 0; i < 3; i++)
                            Container(
                              height: 3,
                              margin: const EdgeInsets.only(bottom: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFF44444B),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 18,
                      right: 18,
                      top: 44,
                      bottom: 22,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: ColoredBox(
                          color: const Color(0xFF1C1C21),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Expanded(
                                child: ShareCover(art: art, title: data.title, radius: 0),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(11, 8, 11, 10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      data.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                                    ),
                                    if (labelLine.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 3),
                                        child: console == null
                                            ? Text(labelLine, style: const TextStyle(color: shareCaption, fontSize: 13))
                                            : ShareConsoleLabel(
                                                label: console.label,
                                                family: console.family,
                                                text: labelLine,
                                                color: shareCaption,
                                                size: 13,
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
                  ],
                ),
              ),
            ),
          ),
          if (rating != null || options.status) ...<Widget>[
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: ShareBox(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 9),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 4,
                  children: <Widget>[
                    if (rating != null) _Rating(value: rating, brightness: Brightness.dark, size: 24),
                    if (rating != null && options.status)
                      const Text('·', style: TextStyle(color: shareCaption, fontSize: 20)),
                    if (options.status) _Status(status: data.status, brightness: Brightness.dark, size: 16),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Il profilo della cartuccia: angoli arrotondati e lo spigolo tagliato in alto a destra.
class _CartridgeClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    const double r = 14;
    const double cut = 30;
    final double w = size.width;
    final double h = size.height;
    return Path()
      ..moveTo(r, 0)
      ..lineTo(w - cut, 0)
      ..lineTo(w, cut)
      ..lineTo(w, h - 8)
      ..quadraticBezierTo(w, h, w - 8, h)
      ..lineTo(8, h)
      ..quadraticBezierTo(0, h, 0, h - 8)
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..close();
  }

  @override
  bool shouldReclip(_CartridgeClipper oldClipper) => false;
}

/// C · Scheda: un cartellino chiaro con più dati.
class GameCardTemplate extends StatelessWidget {
  const GameCardTemplate({super.key, required this.data, required this.art, required this.options});

  static const Color _ink = Color(0xFF2C2C2C);
  static const Color _muted = Color(0xFF6B6B6B);

  final GameShareData data;
  final ShareCoverArt art;
  final GameShareOptions options;

  @override
  Widget build(BuildContext context) {
    final double? rating = options.rating ? data.rating : null;
    final ShareConsole? console = options.console && data.consoles.isNotEmpty ? data.consoles.first : null;
    final String? format = options.console ? data.formatText : null;
    final List<(String, Widget)> cells = <(String, Widget)>[
      if (rating != null) ('Voto', _Rating(value: rating, brightness: Brightness.light, size: 17)),
      if (options.status) ('Stato', _Status(status: data.status, brightness: Brightness.light, size: 15)),
      if (console != null)
        (
          'Console',
          ShareConsoleLabel(
            label: console.label,
            family: console.family,
            text: data.consoles.length > 1 ? '${console.label} +${data.consoles.length - 1}' : console.label,
            color: _ink,
            size: 15,
            weight: FontWeight.w600,
          ),
        ),
      if (format != null)
        (
          'Formato',
          Text(
            format,
            style: const TextStyle(color: _ink, fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
    ];
    return ShareCanvas(
      background: ShareBackdrop(background: options.background, art: art),
      child: Center(
        child: Container(
          width: 296,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: const Color(0xFFF4EFE6), borderRadius: BorderRadius.circular(20)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                height: 180,
                child: ShareCover(art: art, title: data.title, radius: 0),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const ShareSignatureLabel(),
                    const SizedBox(height: 6),
                    Text(
                      data.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _ink, fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                    if (data.subtitle.isNotEmpty)
                      Text(
                        data.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _muted, fontSize: 13),
                      ),
                    for (int row = 0; row < cells.length; row += 2)
                      Padding(
                        padding: EdgeInsets.only(top: row == 0 ? 12 : 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Expanded(child: _Cell(cell: cells[row])),
                            Expanded(child: row + 1 < cells.length ? _Cell(cell: cells[row + 1]) : const SizedBox()),
                          ],
                        ),
                      ),
                    if (data.footnote.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 12),
                      const _DashedLine(color: Color(0xFFB3B3B3)),
                      const SizedBox(height: 8),
                      Text(
                        data.footnote,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _muted, fontSize: 13),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Intestazione del cartellino: icona dell'app e «GameShelf · scheda».
class ShareSignatureLabel extends StatelessWidget {
  const ShareSignatureLabel({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Image.asset('assets/icona_app.png', width: 18, height: 18, filterQuality: FilterQuality.medium),
        ),
        const SizedBox(width: 6),
        const Text(
          'GameShelf · scheda',
          style: TextStyle(color: Color(0xFF854F0B), fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.4),
        ),
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.cell});

  final (String, Widget) cell;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(cell.$1, style: const TextStyle(color: Color(0xFF878787), fontSize: 12)),
        const SizedBox(height: 2),
        cell.$2,
      ],
    );
  }
}

/// La riga tratteggiata del cartellino.
class _DashedLine extends StatelessWidget {
  const _DashedLine({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 1,
      width: double.infinity,
      child: CustomPaint(painter: _DashPainter(color)),
    );
  }
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 7) {
      canvas.drawLine(Offset(x, 0.5), Offset((x + 4).clamp(0, size.width), 0.5), paint);
    }
  }

  @override
  bool shouldRepaint(_DashPainter oldDelegate) => oldDelegate.color != color;
}
