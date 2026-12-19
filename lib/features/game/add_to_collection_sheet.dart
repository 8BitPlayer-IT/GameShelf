import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data/game_repository.dart';
import '../../ui/widgets.dart';
import '../library/library_screen.dart';
import 'game_picker_screen.dart';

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

  final List<GameChoice>? picked = await pickGames(
    context,
    title: 'Scegli dalla libreria',
    search: (String query) => ref.read(gameRepositoryProvider).searchGamesForCollection(collectionId, query),
  );
  if (picked == null || picked.isEmpty || !context.mounted) return;

  final GameRepository repository = ref.read(gameRepositoryProvider);
  for (final GameChoice game in picked) {
    await repository.setMembership(game.id, collectionId, member: true);
  }
  if (context.mounted) {
    showMessage(
      context,
      picked.length == 1 ? '«${picked.single.title}» aggiunto alla collection' : '${picked.length} giochi aggiunti',
    );
  }
}
