import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/native_bridge.dart';
import '../../data/game_repository.dart';
import '../../data/settings_repository.dart';
import '../../domain/widget_config.dart';
import '../../ui/widgets.dart';
import '../game/game_picker_screen.dart';

/// Passa al widget la configurazione salvata e lo ridisegna.
///
/// Si chiama a ogni modifica e ogni volta che si esce dall'app: così il widget
/// si allinea anche dopo un ripristino da backup, che riscrive le impostazioni.
Future<void> syncCoverWidget(SettingsRepository settings) async {
  final WidgetConfig config = WidgetConfig.decode(await settings.read(SettingsRepository.coverWidget));
  await NativeBridge.configureCoverWidget(intervalHours: config.intervalHours, gameIds: config.effectiveGameIds);
}

/// Impostazioni → Widget: quali copertine mostra il widget e ogni quanto cambiano.
class WidgetSettingsScreen extends ConsumerStatefulWidget {
  const WidgetSettingsScreen({super.key});

  @override
  ConsumerState<WidgetSettingsScreen> createState() => _WidgetSettingsScreenState();
}

class _WidgetSettingsScreenState extends ConsumerState<WidgetSettingsScreen> {
  /// Posizione del cursore mentre lo si trascina: si salva solo al rilascio.
  double? _draggingHours;

  /// I giochi delle scelte, per mostrarne copertina e titolo; si ricaricano
  /// quando cambiano gli id.
  Future<List<GameChoice>>? _chosen;
  List<int>? _chosenIds;

  Future<void> _save(WidgetConfig config) async {
    final SettingsRepository settings = ref.read(settingsRepositoryProvider);
    await settings.set(SettingsRepository.coverWidget, config.encode());
    await syncCoverWidget(settings);
  }

  Future<List<GameChoice>> _chosenGames(List<int> ids) {
    if (_chosen == null || _chosenIds == null || !_sameIds(_chosenIds!, ids)) {
      _chosenIds = ids;
      _chosen = ref.read(gameRepositoryProvider).gameChoicesByIds(ids);
    }
    return _chosen!;
  }

  static bool _sameIds(List<int> a, List<int> b) =>
      a.length == b.length && <int>{...a}.containsAll(b);

  Future<void> _pickSingle(WidgetConfig config, List<GameChoice> current) async {
    final List<GameChoice>? picked = await pickGames(
      context,
      title: 'Gioco del widget',
      search: ref.read(gameRepositoryProvider).searchGamesWithCover,
      initial: current,
      single: true,
      emptyMessage: 'Nessun gioco ha ancora una copertina.',
    );
    if (picked == null || picked.isEmpty) return;
    await _save(config.copyWith(singleGameId: picked.single.id));
  }

  Future<void> _pickMany(WidgetConfig config, List<GameChoice> current) async {
    final List<GameChoice>? picked = await pickGames(
      context,
      title: 'Giochi del widget',
      search: ref.read(gameRepositoryProvider).searchGamesWithCover,
      initial: current,
      allowEmpty: true,
      confirmLabel: 'Fatto',
      emptyMessage: 'Nessun gioco ha ancora una copertina.',
    );
    if (picked == null) return;
    await _save(config.copyWith(gameIds: <int>[for (final GameChoice game in picked) game.id]));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AsyncValue<WidgetConfig> value = ref.watch(widgetConfigProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Widget'), flexibleSpace: const SkinBarBackground()),
      body: value.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object e, _) => EmptyState(icon: Icons.error_outline, title: 'Errore', message: '$e'),
        data: (WidgetConfig config) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: <Widget>[
            Text(
              'Il widget mostra la copertina di un gioco della libreria; toccandolo si apre la sua scheda. '
              'Per aggiungerlo tieni premuto su uno spazio vuoto della schermata home, poi Widget → GameShelf.',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Quali copertine',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  RadioGroup<WidgetSource>(
                    groupValue: config.source,
                    onChanged: (WidgetSource? source) => source == null ? null : _save(config.copyWith(source: source)),
                    child: Column(
                      children: <Widget>[
                        for (final WidgetSource source in WidgetSource.values)
                          RadioListTile<WidgetSource>(
                            contentPadding: EdgeInsets.zero,
                            value: source,
                            title: Text(source.label),
                            subtitle: Text(source.description),
                          ),
                      ],
                    ),
                  ),
                  if (config.source != WidgetSource.tutta) ...<Widget>[
                    const Divider(height: 20),
                    _choiceSection(config),
                  ],
                ],
              ),
            ),
            if (config.source != WidgetSource.singolo) ...<Widget>[
              const SizedBox(height: 12),
              _intervalSection(config),
            ],
          ],
        ),
      ),
    );
  }

  Widget _choiceSection(WidgetConfig config) {
    final ThemeData theme = Theme.of(context);
    final bool single = config.source == WidgetSource.singolo;
    final List<int> ids = single ? <int>[?config.singleGameId] : config.gameIds;
    return FutureBuilder<List<GameChoice>>(
      future: _chosenGames(ids),
      builder: (BuildContext context, AsyncSnapshot<List<GameChoice>> snapshot) {
        final List<GameChoice> games = snapshot.data ?? const <GameChoice>[];
        // Giochi scelti che nel frattempo hanno perso la copertina: il widget
        // non li può mostrare, e se non ne resta nessuno pesca da tutti.
        final List<GameChoice> usable = <GameChoice>[for (final GameChoice g in games) if (g.coverPath != null) g];
        final String fallback = 'Finché non ne scegli, il widget pesca da tutta la libreria.';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (single) ...<Widget>[
              if (usable.isEmpty)
                Text('Nessun gioco scelto. $fallback', style: theme.textTheme.bodyMedium)
              else
                GameChoiceCard(game: usable.single, trailing: const SizedBox(width: 8)),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  onPressed: () => _pickSingle(config, usable),
                  icon: const Icon(Icons.image_search),
                  label: Text(usable.isEmpty ? 'Scegli il gioco' : 'Cambia gioco'),
                ),
              ),
            ] else ...<Widget>[
              Text(
                usable.isEmpty
                    ? 'Nessun gioco scelto. $fallback'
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
                  onPressed: () => _pickMany(config, usable),
                  icon: const Icon(Icons.checklist),
                  label: Text(usable.isEmpty ? 'Scegli i giochi' : 'Modifica la scelta'),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _intervalSection(WidgetConfig config) {
    final ThemeData theme = Theme.of(context);
    final int hours = (_draggingHours ?? config.intervalHours.toDouble()).round();
    return SectionCard(
      title: 'Ogni quanto cambia',
      trailing: Text(
        WidgetConfig.intervalLabel(hours),
        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Slider(
            value: hours.toDouble(),
            min: WidgetConfig.minHours.toDouble(),
            max: WidgetConfig.maxHours.toDouble(),
            divisions: WidgetConfig.maxHours - WidgetConfig.minHours,
            label: WidgetConfig.intervalLabel(hours),
            onChanged: (double v) => setState(() => _draggingHours = v),
            onChangeEnd: (double v) async {
              await _save(config.copyWith(intervalHours: v.round()));
              if (mounted) setState(() => _draggingHours = null);
            },
          ),
          Text(
            'Android sveglia il widget una volta all\'ora e con un po\' di tolleranza: il cambio può '
            'arrivare qualche minuto dopo l\'ora esatta.',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () async {
                await NativeBridge.rotateCoverWidget();
                if (mounted) showMessage(context, 'Copertina del widget cambiata');
              },
              icon: const Icon(Icons.shuffle),
              label: const Text('Cambia copertina adesso'),
            ),
          ),
        ],
      ),
    );
  }
}
