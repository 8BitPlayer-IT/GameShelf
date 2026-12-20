import 'package:flutter/material.dart';

import '../../ui/widgets.dart';
import 'share_kit.dart';

/// La pagina «Condividi»: l'anteprima dei modelli da scorrere, le opzioni sotto e il
/// pulsante che crea l'immagine del modello visibile e apre il menu di Android.
class SharePager extends StatefulWidget {
  const SharePager({
    super.key,
    required this.title,
    required this.names,
    required this.builder,
    required this.options,
    required this.fileName,
  });

  final String title;

  /// Nome di ogni modello, nell'ordine delle pagine.
  final List<String> names;

  /// Il modello numero `index`, disegnato su una tela di [shareCanvasSize].
  final Widget Function(BuildContext context, int index) builder;
  final Widget options;

  /// Nome del file dell'immagine, senza estensione.
  final String fileName;

  @override
  State<SharePager> createState() => _SharePagerState();
}

class _SharePagerState extends State<SharePager> {
  final PageController _controller = PageController();
  late final List<GlobalKey> _keys = <GlobalKey>[for (final String _ in widget.names) GlobalKey()];
  int _page = 0;
  bool _sharing = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _share() async {
    setState(() => _sharing = true);
    try {
      await shareCapture(_keys[_page], widget.fileName);
    } on Exception catch (e) {
      if (mounted) showMessage(context, 'Impossibile creare l\'immagine: $e');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title), flexibleSpace: const SkinBarBackground()),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: widget.names.length,
                onPageChanged: (int page) => setState(() => _page = page),
                itemBuilder: (BuildContext context, int index) => Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: shareCanvasSize.aspectRatio,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: const <BoxShadow>[
                            BoxShadow(color: Color(0x40000000), blurRadius: 16, offset: Offset(0, 6)),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          // L'anteprima è la tela vera, rimpicciolita: si cattura quella.
                          child: FittedBox(
                            child: RepaintBoundary(key: _keys[index], child: widget.builder(context, index)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                for (int i = 0; i < widget.names.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _page ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _page ? theme.colorScheme.primary : theme.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${widget.names[_page]} · scorri per gli altri modelli',
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 4), child: widget.options),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _sharing ? null : _share,
                  icon: _sharing
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.share_outlined),
                  label: const Text('Condividi'),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Interruttore di un'opzione, per esempio «Voto».
class ShareToggle extends StatelessWidget {
  const ShareToggle({super.key, required this.label, required this.icon, required this.value, required this.onChanged});

  final String label;
  final IconData icon;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      avatar: value ? null : Icon(icon, size: 18),
      label: Text(label),
      selected: value,
      onSelected: onChanged,
    );
  }
}
