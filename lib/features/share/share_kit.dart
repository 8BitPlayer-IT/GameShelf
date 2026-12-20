import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../ui/console_icons.dart';

/// Pezzi comuni alle immagini da condividere (scheda di un gioco e statistiche).
///
/// Ogni immagine si disegna su una tela fissa di [shareCanvasSize] punti, nel formato
/// delle storie (9:16), e si cattura a [shareCanvasSize] × 3: 1080 × 1920 pixel.
/// La tela ignora la dimensione del testo scelta nel telefono, così l'impaginazione è
/// sempre quella prevista e l'immagine è uguale per tutti.
const Size shareCanvasSize = Size(360, 640);

/// Bianco attenuato per le righe secondarie sugli sfondi scuri.
const Color shareCaption = Color(0xB3FFFFFF);

/// Sfondo scuro neutro.
const Color shareDark = Color(0xFF15151A);

/// Sfondo delle immagini di un gioco.
enum ShareBackground {
  copertina('Copertina'),
  scuro('Scuro'),
  colore('Colore');

  const ShareBackground(this.label);
  final String label;
}

/// La copertina pronta per le immagini: intera, in miniatura (per lo sfondo sfocato e
/// il mosaico), le sue proporzioni e un colore scuro preso dai suoi toni.
class ShareCoverArt {
  const ShareCoverArt({this.image, this.thumb, this.aspect = 0.75, this.tint = const Color(0xFF26262E)});

  final ImageProvider? image;
  final ImageProvider? thumb;

  /// Larghezza / altezza.
  final double aspect;
  final Color tint;

  static ImageProvider thumbOf(File file) => ResizeImage(FileImage(file), width: 160);

  /// Legge dimensioni e colore medio della copertina; senza file, una copertina vuota.
  static Future<ShareCoverArt> load(File? file) async {
    if (file == null || !file.existsSync()) return const ShareCoverArt();
    try {
      final Uint8List bytes = await file.readAsBytes();
      final ui.ImmutableBuffer buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final ui.ImageDescriptor descriptor = await ui.ImageDescriptor.encoded(buffer);
      final double aspect = descriptor.width / descriptor.height;
      // Il colore medio da un'immagine di 8 × 8 pixel: basta e avanza.
      final ui.Codec codec = await descriptor.instantiateCodec(targetWidth: 8, targetHeight: 8);
      final ui.Image small = (await codec.getNextFrame()).image;
      final ByteData? pixels = await small.toByteData();
      small.dispose();
      codec.dispose();
      descriptor.dispose();
      buffer.dispose();
      return ShareCoverArt(
        image: ResizeImage(FileImage(file), width: 960, policy: ResizeImagePolicy.fit),
        thumb: thumbOf(file),
        aspect: aspect.isFinite && aspect > 0 ? aspect.clamp(0.4, 2.5) : 0.75,
        tint: pixels == null ? const Color(0xFF26262E) : darkTint(averageColor(pixels)),
      );
    } on Exception {
      return const ShareCoverArt();
    }
  }

  /// Carica in anticipo le immagini, così la cattura non trova buchi.
  Future<void> precache(BuildContext context) async {
    for (final ImageProvider provider in <ImageProvider>[?image, ?thumb]) {
      await precacheImage(provider, context, onError: (_, _) {});
    }
  }
}

/// Colore medio di pixel RGBA.
Color averageColor(ByteData rgba) {
  int r = 0, g = 0, b = 0, n = 0;
  for (int i = 0; i + 3 < rgba.lengthInBytes; i += 4) {
    if (rgba.getUint8(i + 3) < 16) continue;
    r += rgba.getUint8(i);
    g += rgba.getUint8(i + 1);
    b += rgba.getUint8(i + 2);
    n++;
  }
  if (n == 0) return const Color(0xFF26262E);
  return Color.fromARGB(255, r ~/ n, g ~/ n, b ~/ n);
}

/// Lo stesso tono, scurito quanto basta perché il testo bianco si legga sempre.
Color darkTint(Color color) {
  final HSLColor hsl = HSLColor.fromColor(color);
  return hsl
      .withLightness((hsl.lightness * 0.55).clamp(0.10, 0.24))
      .withSaturation((hsl.saturation * 1.1).clamp(0.0, 0.75))
      .toColor();
}

/// La tela di un'immagine: sfondo, contenuto e in fondo la firma di GameShelf.
class ShareCanvas extends StatelessWidget {
  const ShareCanvas({super.key, required this.background, required this.child});

  final Widget background;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final TextStyle base = (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).copyWith(
      color: Colors.white,
      fontSize: 14,
      height: 1.25,
      decoration: TextDecoration.none,
    );
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: SizedBox.fromSize(
        size: shareCanvasSize,
        child: DefaultTextStyle(
          style: base,
          child: ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                background,
                Padding(padding: const EdgeInsets.only(bottom: 44), child: child),
                const Positioned(left: 0, right: 0, bottom: 18, child: ShareSignature()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// «GameShelf» con l'icona dell'app.
class ShareSignature extends StatelessWidget {
  const ShareSignature({super.key, this.color = const Color(0xD9FFFFFF), this.size = 14});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.3),
          child: Image.asset(
            'assets/icona_app.png',
            width: size + 6,
            height: size + 6,
            filterQuality: FilterQuality.medium,
          ),
        ),
        SizedBox(width: size * 0.5),
        Text(
          'GameShelf',
          style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

/// Sfondo delle immagini di un gioco: la copertina sfocata e scurita, un grigio scuro,
/// o il colore della copertina.
class ShareBackdrop extends StatelessWidget {
  const ShareBackdrop({super.key, required this.background, required this.art});

  final ShareBackground background;
  final ShareCoverArt art;

  @override
  Widget build(BuildContext context) {
    final ImageProvider? thumb = art.thumb;
    if (background == ShareBackground.copertina && thumb != null) {
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          ColoredBox(color: art.tint),
          // Ingrandita un poco: ai bordi la sfocatura non si dirada.
          Transform.scale(
            scale: 1.25,
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: Image(image: thumb, fit: BoxFit.cover, filterQuality: FilterQuality.medium),
            ),
          ),
          const ColoredBox(color: Color(0x73000000)),
        ],
      );
    }
    return ColoredBox(color: background == ShareBackground.colore ? art.tint : shareDark);
  }
}

/// La copertina, o al suo posto un riquadro con il titolo.
class ShareCover extends StatelessWidget {
  const ShareCover({super.key, required this.art, required this.title, this.radius = 14});

  final ShareCoverArt art;
  final String title;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final ImageProvider? image = art.image;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: image != null
          ? Image(image: image, fit: BoxFit.cover, filterQuality: FilterQuality.medium)
          : ColoredBox(
              color: const Color(0xFF2E2E38),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(Icons.sports_esports_outlined, color: Color(0x80FFFFFF), size: 36),
                      const SizedBox(height: 8),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// Riquadro scuro e trasparente, come quelli del salvaschermo: si legge su ogni sfondo.
class ShareBox extends StatelessWidget {
  const ShareBox({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 10, 16, 12),
    this.color = const Color(0x66000000),
  });

  final Widget child;
  final EdgeInsets padding;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x29FFFFFF)),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Etichetta arrotondata con un'icona: lo stato o una console.
class SharePill extends StatelessWidget {
  const SharePill({super.key, required this.leading, required this.text, this.color = Colors.white});

  final Widget leading;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(color: const Color(0x1FFFFFFF), borderRadius: BorderRadius.circular(999)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(9, 4, 11, 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            leading,
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Icona di una console accanto a un testo.
class ShareConsoleLabel extends StatelessWidget {
  const ShareConsoleLabel({
    super.key,
    required this.label,
    required this.family,
    required this.text,
    this.color = Colors.white,
    this.size = 14,
    this.weight = FontWeight.w400,
  });

  final String label;
  final String family;
  final String text;
  final Color color;
  final double size;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ConsoleIcon(label: label, family: family, size: size + 3, color: color),
        SizedBox(width: size * 0.4),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontSize: size, fontWeight: weight),
          ),
        ),
      ],
    );
  }
}

/// Cattura l'immagine disegnata sotto [boundaryKey] a 1080 × 1920 e apre il menu
/// «Condividi» di Android. [name] diventa il nome del file.
Future<void> shareCapture(GlobalKey boundaryKey, String name) async {
  final RenderObject? object = boundaryKey.currentContext?.findRenderObject();
  if (object is! RenderRepaintBoundary) return;
  final ui.Image image = await object.toImage(pixelRatio: 3);
  final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  if (png == null) return;

  // Una cartella sola, svuotata a ogni condivisione: le immagini di prima non servono più.
  final Directory folder = Directory(p.join((await getTemporaryDirectory()).path, 'condivisione'));
  if (folder.existsSync()) await folder.delete(recursive: true);
  await folder.create(recursive: true);
  final File file = File(p.join(folder.path, '$name.png'));
  await file.writeAsBytes(png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
  await SharePlus.instance.share(ShareParams(files: <XFile>[XFile(file.path, mimeType: 'image/png')]));
}
