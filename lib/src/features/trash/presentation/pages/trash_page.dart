import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:openkey/dependency_injection.dart';
import 'package:openkey/src/src.dart';

enum _TrashTab { entries, cards, crypto, secrets }

class TrashPage extends StatefulWidget {
  const TrashPage({super.key});

  @override
  State<TrashPage> createState() => _TrashPageState();
}

class _TrashPageState extends State<TrashPage>
    with SingleTickerProviderStateMixin {
  StreamSubscription<List<TrashItem>>? _sub;
  late final TabController _tabs;
  List<TrashItem> _items = const [];
  final Set<String> _selected = {};
  bool _loading = true;
  bool _busy = false;

  _TrashTab get _tab => _TrashTab.values[_tabs.index];

  bool get _selecting => _selected.isNotEmpty;

  List<TrashItem> _itemsFor(_TrashTab tab) {
    return switch (tab) {
      _TrashTab.entries =>
        _items.where((i) => i.kind == TrashItemKind.entry).toList(),
      _TrashTab.cards =>
        _items.where((i) => i.kind == TrashItemKind.card).toList(),
      _TrashTab.crypto =>
        _items.where((i) => i.kind == TrashItemKind.cryptoWallet).toList(),
      _TrashTab.secrets =>
        _items.where((i) => i.kind == TrashItemKind.secret).toList(),
    };
  }

  List<TrashItem> get _visible => _itemsFor(_tab);

  List<TrashItem> get _selectedItems =>
      _items.where((i) => _selected.contains(i.uuid)).toList();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: _TrashTab.values.length, vsync: this)
      ..addListener(() {
        if (_tabs.indexIsChanging) return;
        setState(_selected.clear);
      });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!OpenKeyProduct.current.allowPro(context, 'trash')) {
        context.pop();
      }
    });
    _sub = sl<TrashService>().watchItems().listen((items) {
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
        _selected.removeWhere((id) => items.every((item) => item.uuid != id));
      });
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    unawaited(_sub?.cancel());
    super.dispose();
  }

  Future<void> _refresh() async {
    await sl<SyncService>().syncNow();
    if (!mounted) return;
    final items = await sl<TrashService>().listItems();
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
      _selected.removeWhere((id) => items.every((item) => item.uuid != id));
    });
  }

  void _clearSelection() => setState(_selected.clear);

  void _toggle(TrashItem item) {
    setState(() {
      if (!_selected.add(item.uuid)) _selected.remove(item.uuid);
    });
  }

  void _select(TrashItem item) {
    HapticFeedback.selectionClick();
    setState(() => _selected.add(item.uuid));
  }

  void _selectAllVisible() {
    setState(() {
      _selected
        ..clear()
        ..addAll(_visible.map((i) => i.uuid));
    });
  }

  Future<void> _restoreSelected() async {
    final items = _selectedItems;
    if (_busy || items.isEmpty) return;
    setState(() => _busy = true);
    try {
      await sl<TrashService>().restoreMany(items);
      if (!mounted) return;
      _clearSelection();
      showMEToast(
        context,
        message: context.s.trashRestored,
        kind: METoastKind.success,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _purgeSelected() async {
    final items = _selectedItems;
    if (items.isEmpty) return;
    final s = context.s;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.deleteForever),
        content: Text(s.deleteForeverConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.deleteForever),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await sl<TrashService>().purgeMany(items);
      if (!mounted) return;
      _clearSelection();
      showMEToast(
        context,
        message: context.s.trashDeletedForever,
        kind: METoastKind.success,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(TrashItem item) async {
    final path = switch (item.kind) {
      TrashItemKind.entry =>
        '${AppRoutes.vault.path}/entry/${item.uuid}?trash=1',
      TrashItemKind.card => '${AppRoutes.wallets.path}/${item.uuid}?trash=1',
      TrashItemKind.cryptoWallet =>
        '${AppRoutes.crypto.path}/${item.uuid}?trash=1',
      TrashItemKind.secret => '${AppRoutes.secrets.path}/${item.uuid}?trash=1',
      TrashItemKind.collection => null,
    };
    if (path == null) return;
    await context.push(path);
  }

  Future<void> _restoreAll() async {
    if (_busy || _items.isEmpty) return;
    setState(() => _busy = true);
    try {
      await sl<TrashService>().restoreMany(_items);
      if (!mounted) return;
      _clearSelection();
      showMEToast(
        context,
        message: context.s.trashRestored,
        kind: METoastKind.success,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _empty() async {
    if (_items.isEmpty) return;
    final s = context.s;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.emptyTrash),
        content: Text(s.emptyTrashConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.emptyTrash),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await sl<TrashService>().empty();
      if (!mounted) return;
      _clearSelection();
      showMEToast(
        context,
        message: context.s.trashEmptied,
        kind: METoastKind.success,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _tabLabel(AppLocalizations s, _TrashTab tab) {
    return switch (tab) {
      _TrashTab.entries => s.trashTabPasswords,
      _TrashTab.cards => s.paymentCards,
      _TrashTab.crypto => s.cryptoWallets,
      _TrashTab.secrets => s.secrets,
    };
  }

  IconData _tabIcon(_TrashTab tab) {
    return switch (tab) {
      _TrashTab.entries => Icons.lock_outline_rounded,
      _TrashTab.cards => Icons.credit_card_rounded,
      _TrashTab.crypto => Icons.currency_bitcoin,
      _TrashTab.secrets => Icons.terminal_rounded,
    };
  }

  Widget _tabPage(AppLocalizations s, _TrashTab tab, bool selecting) {
    final visible = _itemsFor(tab);
    final list = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (_loading)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: CircularProgressIndicator()),
          )
        else if (visible.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: MEEmptyState(
                icon: Icons.delete_outline_rounded,
                title: Text(s.trashEmpty),
                message: Text(s.trashEmptyMessage),
              ),
            ),
          )
        else
          SliverList.builder(
            itemCount: visible.length,
            itemBuilder: (context, index) {
              final item = visible[index];
              return _TrashTile(
                item: item,
                selected: _selected.contains(item.uuid),
                selecting: selecting,
                position: ItemPosition.fromIndex(index, visible.length),
                onTap: () {
                  if (selecting) {
                    _toggle(item);
                    return;
                  }
                  _open(item);
                },
                onLongPress: () {
                  if (selecting) {
                    _toggle(item);
                    return;
                  }
                  _select(item);
                },
              );
            },
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );

    if (selecting) return list;
    return MERefreshIndicator(
      edgeOffset: 8,
      displacement: 16,
      onRefresh: _refresh,
      child: list,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final visible = _visible;
    final selecting = _selecting;

    return MESliverScaffold(
      title: s.trash,
      centerTitle: false,
      extendedAppBar: false,
      customAppBar: selecting
          ? AppBar(
              leading: IconButton(
                onPressed: _clearSelection,
                icon: const Icon(Icons.close_rounded),
              ),
              title: Text('${_selected.length} ${s.selectedItems}'),
              actions: [
                Checkbox(
                  value:
                      visible.isNotEmpty &&
                      visible.every((i) => _selected.contains(i.uuid)),
                  shape: const CircleBorder(),
                  onChanged: (v) {
                    if (v ?? false) {
                      _selectAllVisible();
                    } else {
                      _clearSelection();
                    }
                  },
                ),
              ],
            )
          : null,
      leadingAppBar: selecting
          ? null
          : IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () => context.pop(),
            ),
      appBarActions: selecting || _items.isEmpty
          ? const []
          : [
              IconButton(
                tooltip: s.restore,
                onPressed: _busy ? null : _restoreAll,
                icon: const Icon(Icons.restore_rounded),
              ),
              IconButton(
                tooltip: s.emptyTrash,
                onPressed: _busy ? null : _empty,
                icon: const Icon(Icons.delete_forever_rounded),
              ),
            ],
      bottomNavigationBar: selecting
          ? TrashSelectingActionBar(
              onRestore: _busy ? () {} : _restoreSelected,
              onDeleteForever: _busy ? () {} : _purgeSelected,
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Container(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(16),
              ),
              padding: const EdgeInsets.all(4),
              child: TabBar(
                controller: _tabs,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                indicator: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelColor: scheme.onSecondaryContainer,
                unselectedLabelColor: scheme.onSurfaceVariant,
                labelStyle: textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                splashBorderRadius: BorderRadius.circular(12),
                tabs: [
                  for (final tab in _TrashTab.values)
                    Tab(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(_tabIcon(tab), size: 18),
                          const SizedBox(width: 6),
                          Text(_tabLabel(s, tab)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                for (final tab in _TrashTab.values) _tabPage(s, tab, selecting),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TrashTile extends StatelessWidget {
  const _TrashTile({
    required this.item,
    required this.selected,
    required this.selecting,
    required this.position,
    required this.onTap,
    required this.onLongPress,
  });

  final TrashItem item;
  final bool selected;
  final bool selecting;
  final ItemPosition position;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final scheme = Theme.of(context).colorScheme;

    if (item.kind == TrashItemKind.card && item.card != null) {
      final card = item.card!;
      return Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.circular(MECorners.extraLarge),
          child: Stack(
            children: [
              IgnorePointer(
                child: MECreditCard(
                  number: card.number,
                  holder: card.holder,
                  expiry: card.expiry,
                  cvc: card.cvc,
                  bankName: card.bank,
                  brand: card.brand.name,
                  interactive: false,
                  border: selected
                      ? Border.all(color: scheme.primary, width: 3)
                      : null,
                ),
              ),
              if (selecting)
                PositionedDirectional(
                  top: 8,
                  start: 8,
                  child: Material(
                    color: scheme.surface.withValues(alpha: 0.9),
                    shape: const CircleBorder(),
                    child: Checkbox(
                      value: selected,
                      shape: const CircleBorder(),
                      onChanged: (_) => onTap(),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    Widget icon;
    if (selecting) {
      icon = Checkbox(value: selected, onChanged: (_) => onTap());
    } else if (item.kind == TrashItemKind.entry && item.entry != null) {
      icon = ResolvedEntryIcon(
        entry: item.entry!,
        size: 22,
        color: scheme.onSecondaryContainer,
        withSurface: true,
        surfaceSize: 40,
        surfaceColor: scheme.secondaryContainer,
      );
    } else if (item.kind == TrashItemKind.cryptoWallet) {
      icon = SettingsIcon(
        Icons.currency_bitcoin,
        backgroundColor: scheme.tertiaryContainer,
        foregroundColor: scheme.onTertiaryContainer,
      );
    } else if (item.kind == TrashItemKind.secret && item.secret != null) {
      icon = SettingsIcon(
        item.secret!.kind.icon,
        backgroundColor: scheme.primaryContainer,
        foregroundColor: scheme.onPrimaryContainer,
      );
    } else {
      icon = SettingsIcon(
        Icons.lock_outline_rounded,
        backgroundColor: scheme.secondaryContainer,
        foregroundColor: scheme.onSecondaryContainer,
      );
    }

    final title = switch (item.kind) {
      TrashItemKind.entry => item.title.isEmpty ? s.untitled : item.title,
      TrashItemKind.cryptoWallet =>
        item.cryptoWallet?.displayName ?? item.title,
      TrashItemKind.secret => item.secret?.displayName ?? item.title,
      _ => item.title.isEmpty ? s.untitled : item.title,
    };

    final subtitle = switch (item.kind) {
      TrashItemKind.entry => [
        if (item.entry?.username.isNotEmpty ?? false) item.entry!.username,
        if (item.entry?.tags.isNotEmpty ?? false) item.entry!.tags.join(' · '),
      ].join('\n'),
      TrashItemKind.cryptoWallet =>
        item.cryptoWallet == null
            ? (item.subtitle ?? '')
            : '${item.cryptoWallet!.network.symbol} · ${item.cryptoWallet!.maskedAddress}',
      TrashItemKind.secret =>
        item.secret?.listSubtitle(context) ?? (item.subtitle ?? ''),
      _ => item.subtitle ?? '',
    };

    final tile = ActionItem(
      key: ValueKey('trash-${item.uuid}'),
      title: title,
      subtitle: subtitle.isEmpty
          ? null
          : Text(
              subtitle,
              style:
                  item.kind == TrashItemKind.cryptoWallet ||
                      item.kind == TrashItemKind.secret
                  ? textThemeSubtitle(context)
                  : null,
            ),
      maxSubtitleLines:
          item.kind == TrashItemKind.entry &&
              (item.entry?.tags.isNotEmpty ?? false)
          ? 2
          : 1,
      selected: selected,
      itemPosition: position,
      icon: icon,
      onTap: onTap,
      onLongPress: onLongPress,
      trailing:
          selecting || item.kind != TrashItemKind.entry || item.entry == null
          ? null
          : IconButton(
              icon: const Icon(Icons.copy_rounded),
              tooltip: s.copyPassword,
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(text: item.entry!.password),
                );
                if (context.mounted) {
                  showMEToast(
                    context,
                    message: s.passwordCopied,
                    kind: METoastKind.success,
                  );
                }
              },
            ),
    );

    if (item.kind == TrashItemKind.cryptoWallet ||
        item.kind == TrashItemKind.secret) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: tile,
      );
    }

    return AdaptiveContentWidth(
      maxWidth: 960,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: tile,
    );
  }

  TextStyle? textThemeSubtitle(BuildContext context) {
    return Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontFamily: 'monospace',
    );
  }
}
