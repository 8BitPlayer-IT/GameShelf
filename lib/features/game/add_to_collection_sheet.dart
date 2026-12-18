import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data/game_repository.dart';
import '../../ui/widgets.dart';
import '../library/library_screen.dart';

/// Aggiunge giochi a una raccolta: creandone uno nuovo oppure scegliendone di già
/// presenti in libreria, così non serve inserirli due volte e unirli dopo.
Future<void> showAddToCollectionSheet(BuildContext context, WidgetRef ref, {required int collectionId}) async {
  final String? choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (BuildContext context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Crea un gioco nuovo'),
            subtitle: const Text('Compili la scheda e il gioco entra subito nella collection'),
            onTap: () => Navigator.of(context).pop('new'),
          ),
          ListTile(
            leading: const Icon(Icons.library_add_check_outlined),
            title: const Text('Scegli giochi già in libreria'),
            subtitle: const Text('Ne puoi selezionare più di uno: restano una voce sola'),
            onTap: () => Navigator.of(context).pop('existing'),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;

  if (choice == 'new') {
    await openGameEditor(context, collectionId: collectionId);
    return;
  }

  // Una pagina intera e non una finestra: con la tastiera aperta una finestra
  // restava alta poche righe, e serve spazio per copertina e console.
  final List<CollectionCandidate>? picked = await Navigator.of(context).push<List<CollectionCandidate>>(
    skinnedRoute<List<CollectionCandidate>>(
      (_) => _ExistingGamesPicker(repository: ref.read(gameRepositoryProvider), collectionId: collectionId),
      fullscreenDialog: true,
    ),
  );
  if (picked == null || picked.isEmpty || !context.mounted) return;

  final GameRepository repository = ref.read(gameRepositoryProvider);
  for (final CollectionCandidate game in picked) {
    await repository.setMembership(game.id, collectionId, member: true);
  }
  if (context.mounted) {
    showMessage(
      context,
      picked.length == 1 ? '«${picked.single.title}» aggiunto alla collection' : '${picked.length} giochi aggiunti',
    );
  }
}

/// Scelta di giochi già in libreria, con le righe disegnate come la vista a
/// elenco della libreria: copertina, titolo, sigle delle console e anno. Le
/// versioni dello stesso gioco su console diverse hanno spesso lo stesso titolo,
/// e solo così si distinguono.
class _ExistingGamesPicker extends StatefulWidget {
  const _ExistingGamesPicker({required this.repository, required this.collectionId});

  final GameRepository repository;
  final int collectionId;

  @override
  State<_ExistingGamesPicker> createState() => _ExistingGamesPickerState();
}

class _ExistingGamesPickerState extends State<_ExistingGamesPicker> {
  late Future<List<CollectionCandidate>> _results;
  final TextEditingController _search = TextEditingController();

  /// Le scelte restano anche se una nuova ricerca le toglie dall'elenco.
  final Map<int, CollectionCandidate> _selected = <int, CollectionCandidate>{};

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

  void _load() => _results = widget.repository.searchGamesForCollection(widget.collectionId, _search.text);

  void _toggle(CollectionCandidate game) => setState(() {
    if (_selected.remove(game.id) == null) _selected[game.id] = game;
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const SkinBarBackground(),
        title: const Text('Scegli dalla libreria'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(
              onPressed: _selected.isEmpty ? null : () => Navigator.of(context).pop(_selected.values.toList()),
              child: Text(_selected.isEmpty ? 'Aggiungi' : 'Aggiungi ${_selected.length}'),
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
            child: FutureBuilder<List<CollectionCandidate>>(
              future: _results,
              builder: (BuildContext context, AsyncSnapshot<List<CollectionCandidate>> snapshot) {
                final List<CollectionCandidate>? games = snapshot.data;
                if (games == null) return const Center(child: CircularProgressIndicator());
                if (games.isEmpty) {
                  return Center(
                    child: Text(_search.text.trim().isEmpty ? 'Nessun gioco disponibile.' : 'Nessun gioco trovato.'),
                  );
                }
                return ListView.separated(
                  // Scorrendo l'elenco la tastiera si chiude e lascia spazio.
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: games.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (BuildContext context, int index) {
                    final CollectionCandidate game = games[index];
                    return _CandidateCard(
                      game: game,
                      selected: _selected.containsKey(game.id),
                      onToggle: () => _toggle(game),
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
class _CandidateCard extends StatelessWidget {
  const _CandidateCard({required this.game, required this.selected, required this.onToggle});

  final CollectionCandidate game;
  final bool selected;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Card(
      child: InkWell(
        onTap: onToggle,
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
              Checkbox(value: selected, onChanged: (_) => onToggle()),
            ],
          ),
        ),
      ),
    );
  }
}
