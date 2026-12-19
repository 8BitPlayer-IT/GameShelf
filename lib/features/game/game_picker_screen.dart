import 'package:flutter/material.dart';

import '../../data/game_repository.dart';
import '../../ui/widgets.dart';

/// Apre la scelta di giochi già in libreria a tutto schermo.
///
/// Restituisce i giochi scelti, o `null` se si torna indietro senza
/// confermare. Con [single] un tocco sceglie il gioco e chiude subito.
Future<List<GameChoice>?> pickGames(
  BuildContext context, {
  required String title,
  required Future<List<GameChoice>> Function(String query) search,
  List<GameChoice> initial = const <GameChoice>[],
  bool single = false,
  bool allowEmpty = false,
  String confirmLabel = 'Aggiungi',
  String emptyMessage = 'Nessun gioco disponibile.',
}) {
  // Una pagina intera e non una finestra: con la tastiera aperta una finestra
  // restava alta poche righe, e serve spazio per copertina e console.
  return Navigator.of(context).push<List<GameChoice>>(
    skinnedRoute<List<GameChoice>>(
      (_) => GamePickerScreen(
        title: title,
        search: search,
        initial: initial,
        single: single,
        allowEmpty: allowEmpty,
        confirmLabel: confirmLabel,
        emptyMessage: emptyMessage,
      ),
      fullscreenDialog: true,
    ),
  );
}

/// Scelta di giochi già in libreria, con le righe disegnate come la vista a
/// elenco della libreria: copertina, titolo, sigle delle console e anno. Le
/// versioni dello stesso gioco su console diverse hanno spesso lo stesso titolo,
/// e solo così si distinguono.
class GamePickerScreen extends StatefulWidget {
  const GamePickerScreen({
    super.key,
    required this.title,
    required this.search,
    this.initial = const <GameChoice>[],
    this.single = false,
    this.allowEmpty = false,
    this.confirmLabel = 'Aggiungi',
    this.emptyMessage = 'Nessun gioco disponibile.',
  });

  final String title;
  final Future<List<GameChoice>> Function(String query) search;

  /// Giochi già scelti all'apertura.
  final List<GameChoice> initial;

  /// Un gioco solo: niente caselle, il tocco sceglie e chiude.
  final bool single;

  /// Si può confermare anche senza giochi scelti (per svuotare una scelta).
  final bool allowEmpty;
  final String confirmLabel;

  /// Testo quando l'elenco è vuoto senza ricerca.
  final String emptyMessage;

  @override
  State<GamePickerScreen> createState() => _GamePickerScreenState();
}

class _GamePickerScreenState extends State<GamePickerScreen> {
  late Future<List<GameChoice>> _results;
  final TextEditingController _search = TextEditingController();

  /// Le scelte restano anche se una nuova ricerca le toglie dall'elenco.
  late final Map<int, GameChoice> _selected = <int, GameChoice>{
    for (final GameChoice game in widget.initial) game.id: game,
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _load() => _results = widget.search(_search.text);

  void _toggle(GameChoice game) {
    if (widget.single) {
      Navigator.of(context).pop(<GameChoice>[game]);
      return;
    }
    setState(() {
      if (_selected.remove(game.id) == null) _selected[game.id] = game;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool canConfirm = widget.allowEmpty || _selected.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const SkinBarBackground(),
        title: Text(widget.title),
        actions: <Widget>[
          if (!widget.single)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton(
                onPressed: canConfirm ? () => Navigator.of(context).pop(_selected.values.toList()) : null,
                child: Text(_selected.isEmpty ? widget.confirmLabel : '${widget.confirmLabel} ${_selected.length}'),
              ),
            ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            // Senza autofocus: all'apertura si vede l'elenco intero, e la
            // tastiera arriva solo se si vuole cercare.
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'Cerca',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Cancella la ricerca',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() {
                          _search.clear();
                          _load();
                        }),
                      ),
              ),
              onChanged: (_) => setState(_load),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<GameChoice>>(
              future: _results,
              builder: (BuildContext context, AsyncSnapshot<List<GameChoice>> snapshot) {
                final List<GameChoice>? games = snapshot.data;
                if (games == null) return const Center(child: CircularProgressIndicator());
                if (games.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _search.text.trim().isEmpty ? widget.emptyMessage : 'Nessun gioco trovato.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  // Scorrendo l'elenco la tastiera si chiude e lascia spazio.
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: games.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (BuildContext context, int index) {
                    final GameChoice game = games[index];
                    return GameChoiceCard(
                      game: game,
                      selected: _selected.containsKey(game.id),
                      single: widget.single,
                      onTap: () => _toggle(game),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Una riga della scelta, sul modello della vista a elenco della libreria.
class GameChoiceCard extends StatelessWidget {
  const GameChoiceCard({
    super.key,
    required this.game,
    this.selected = false,
    this.single = false,
    this.onTap,
    this.trailing,
  });

  final GameChoice game;
  final bool selected;

  /// Scelta di un gioco solo: al posto della casella, un segno di spunta sul
  /// gioco scelto adesso.
  final bool single;
  final VoidCallback? onTap;

  /// Sostituisce la casella, per usare la riga fuori dalla scelta.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Widget end =
        trailing ??
        (single
            ? Padding(
                padding: const EdgeInsets.all(12),
                child: Icon(selected ? Icons.check_circle : null, color: theme.colorScheme.primary),
              )
            : Checkbox(value: selected, onChanged: onTap == null ? null : (_) => onTap!()));
    return Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 48,
                height: 64,
                child: CoverImage(path: game.coverPath, title: game.title, borderRadius: 8, cacheWidth: 140),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      game.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    ConsoleBadges(labels: game.consoleLabels, max: 4, trailing: game.releaseYear?.toString()),
                  ],
                ),
              ),
              end,
            ],
          ),
        ),
      ),
    );
  }
}
