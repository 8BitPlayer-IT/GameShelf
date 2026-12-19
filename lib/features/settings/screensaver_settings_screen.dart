import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/native_bridge.dart';
import '../../data/game_repository.dart';
import '../../data/settings_repository.dart';
import '../../domain/screensaver_config.dart';
import '../../ui/widgets.dart';
import '../game/game_picker_screen.dart';

/// Passa al salvaschermo la configurazione salvata.
///
/// Si chiama a ogni modifica e ogni volta che si esce dall'app, come per il
/// widget: così si allinea anche dopo un ripristino da backup.
Future<void> syncScreensaver(SettingsRepository settings) async {
  final ScreensaverConfig config = ScreensaverConfig.decode(await settings.read(SettingsRepository.screensaver));
  await NativeBridge.configureScreensaver(
    seconds: config.seconds,
    gameIds: config.effectiveGameIds,
    showInfo: config.showInfo,
    showClock: config.showClock,
    dim: config.dim,
  );
}

/// Apre Impostazioni → Salvaschermo: dalla voce delle impostazioni, o
/// dall'ingranaggio accanto a GameShelf nelle impostazioni di Android.
Future<void> openScreensaverSettings(BuildContext context) {
  return Navigator.of(context).push<void>(skinnedRoute<void>((_) => const ScreensaverSettingsScreen()));
}

/// Impostazioni → Salvaschermo: le copertine della libreria a tutto schermo,
/// mentre il telefono è in carica.
class ScreensaverSettingsScreen extends ConsumerStatefulWidget {
  const ScreensaverSettingsScreen({super.key});

  @override
  ConsumerState<ScreensaverSettingsScreen> createState() => _ScreensaverSettingsScreenState();
}

class _ScreensaverSettingsScreenState extends ConsumerState<ScreensaverSettingsScreen> {
  Future<List<GameChoice>>? _chosen;
  List<int>? _chosenIds;

  Future<void> _save(ScreensaverConfig config) async {
    final SettingsRepository settings = ref.read(settingsRepositoryProvider);
    await settings.set(SettingsRepository.screensaver, config.encode());
    await syncScreensaver(settings);
  }

  Future<List<GameChoice>> _chosenGames(List<int> ids) {
    final List<int>? previous = _chosenIds;
    if (_chosen == null || previous == null || previous.length != ids.length || !previous.toSet().containsAll(ids)) {
      _chosenIds = ids;
      _chosen = ref.read(gameRepositoryProvider).gameChoicesByIds(ids);
    }
    return _chosen!;
  }

  Future<void> _pick(ScreensaverConfig config, List<GameChoice> current) async {
    final List<GameChoice>? picked = await pickGames(
      context,
      title: 'Giochi del salvaschermo',
      search: ref.read(gameRepositoryProvider).searchGamesWithCover,
      initial: current,
      allowEmpty: true,
      confirmLabel: 'Fatto',
      emptyMessage: 'Nessun gioco ha ancora una copertina.',
    );
    if (picked == null) return;
    await _save(config.copyWith(gameIds: <int>[for (final GameChoice game in picked) game.id]));
  }

  Future<void> _openSystemSettings() async {
    if (!await NativeBridge.openScreensaverSettings() && mounted) {
      showMessage(context, 'Questo telefono non ha le impostazioni del salvaschermo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AsyncValue<ScreensaverConfig> value = ref.watch(screensaverConfigProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Salvaschermo'), flexibleSpace: const SkinBarBackground()),
      body: value.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object e, _) => EmptyState(icon: Icons.error_outline, title: 'Errore', message: '$e'),
        data: (ScreensaverConfig config) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: <Widget>[
            Text(
              'Mentre il telefono è in carica, Android può mostrare le copertine della libreria a tutto '
              'schermo, una dopo l\'altra. Il salvaschermo si attiva dalle impostazioni di Android: '
              'scegli GameShelf e da lì puoi anche provarlo subito.',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: _openSystemSettings,
                icon: const Icon(Icons.open_in_new),
                label: const Text('Apri le impostazioni di Android'),
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Quali copertine',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  RadioGroup<bool>(
                    groupValue: config.onlyChosen,
                    onChanged: (bool? only) => only == null ? null : _save(config.copyWith(onlyChosen: only)),
                    child: const Column(
                      children: <Widget>[
                        RadioListTile<bool>(
                          contentPadding: EdgeInsets.zero,
                          value: false,
                          title: Text('Tutta la libreria'),
                          subtitle: Text('Tutti i giochi che hanno una copertina, in ordine casuale'),
                        ),
                        RadioListTile<bool>(
                          contentPadding: EdgeInsets.zero,
                          value: true,
                          title: Text('Giochi scelti'),
                          subtitle: Text('Solo quelli che scegli tu'),
                        ),
                      ],
                    ),
                  ),
                  if (config.onlyChosen) ...<Widget>[const Divider(height: 20), _chosenSection(config)],
                ],
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Ogni copertina resta',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final int seconds in ScreensaverConfig.durations)
                    ChoiceChip(
                      label: Text(ScreensaverConfig.durationLabel(seconds)),
                      selected: config.seconds == seconds,
                      onSelected: (_) => _save(config.copyWith(seconds: seconds)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Cosa mostrare',
              child: Column(
                children: <Widget>[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.subtitles_outlined),
                    title: const Text('Titolo e anno'),
                    value: config.showInfo,
                    onChanged: (bool v) => _save(config.copyWith(showInfo: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.schedule),
                    title: const Text('Orologio'),
                    value: config.showClock,
                    onChanged: (bool v) => _save(config.copyWith(showClock: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.nightlight_outlined),
                    title: const Text('Schermo più scuro'),
                    subtitle: const Text('Per la notte, sul comodino'),
                    value: config.dim,
                    onChanged: (bool v) => _save(config.copyWith(dim: v)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chosenSection(ScreensaverConfig config) {
    final ThemeData theme = Theme.of(context);
    return FutureBuilder<List<GameChoice>>(
      future: _chosenGames(config.gameIds),
      builder: (BuildContext context, AsyncSnapshot<List<GameChoice>> snapshot) {
        final List<GameChoice> usable = <GameChoice>[
          for (final GameChoice g in snapshot.data ?? const <GameChoice>[])
            if (g.coverPath != null) g,
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              usable.isEmpty
                  ? 'Nessun gioco scelto. Finché non ne scegli, il salvaschermo mostra tutta la libreria.'
                  : usable.length == 1
                  ? '1 gioco scelto'
                  : '${usable.length} giochi scelti',
              style: theme.textTheme.bodyMedium,
            ),
            if (usable.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              SizedBox(
                height: 72,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: usable.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (BuildContext context, int index) => SizedBox(
                    width: 54,
                    child: Tooltip(
                      message: usable[index].title,
                      child: CoverImage(
                        path: usable[index].coverPath,
                        title: usable[index].title,
                        borderRadius: 8,
                        cacheWidth: 160,
                      ),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: () => _pick(config, usable),
                icon: const Icon(Icons.checklist),
                label: Text(usable.isEmpty ? 'Scegli i giochi' : 'Modifica la scelta'),
              ),
            ),
          ],
        );
      },
    );
  }
}
