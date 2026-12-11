import 'package:flutter/material.dart';
import '../services/home_shortcut_service.dart';
import '../siakad/api.dart';
import '../theme/markaz_theme.dart';
import '../widgets/markaz_components.dart';

class HomeShortcutCustomizerSheet extends StatefulWidget {
  const HomeShortcutCustomizerSheet({
    super.key,
    required this.initialIds,
    required this.santriMe,
  });

  final List<String> initialIds;
  final Json? santriMe;

  @override
  State<HomeShortcutCustomizerSheet> createState() =>
      _HomeShortcutCustomizerSheetState();
}

class _HomeShortcutCustomizerSheetState
    extends State<HomeShortcutCustomizerSheet> {
  late List<String> _selectedIds;

  @override
  void initState() {
    super.initState();
    _selectedIds = HomeShortcutService.sanitizeIds(widget.initialIds);
  }

  void _addShortcut(String id) {
    if (_selectedIds.contains(id)) return;
    setState(() => _selectedIds = <String>[..._selectedIds, id]);
  }

  void _removeShortcut(String id) {
    setState(
        () => _selectedIds = _selectedIds.where((item) => item != id).toList());
  }

  void _moveUp(int index) {
    if (index <= 0) return;
    setState(() {
      final next = List<String>.of(_selectedIds);
      final item = next.removeAt(index);
      next.insert(index - 1, item);
      _selectedIds = next;
    });
  }

  void _moveDown(int index) {
    if (index >= _selectedIds.length - 1) return;
    setState(() {
      final next = List<String>.of(_selectedIds);
      final item = next.removeAt(index);
      next.insert(index + 1, item);
      _selectedIds = next;
    });
  }

  void _reorder(int oldIndex, int newIndex) {
    setState(() {
      final next = List<String>.of(_selectedIds);
      var target = newIndex;
      if (oldIndex < target) target -= 1;
      final item = next.removeAt(oldIndex);
      next.insert(target, item);
      _selectedIds = next;
    });
  }

  void _resetDefault() {
    setState(() {
      _selectedIds = List<String>.of(HomeShortcutService.defaultCustomizableIds);
    });
  }

  @override
  Widget build(BuildContext context) {
    final available =
        HomeShortcutService.availableShortcutsFor(widget.santriMe);
    final activeItems = <HomeShortcutItem>[
      for (final id in _selectedIds)
        if (HomeShortcutService.byId(id) != null &&
            HomeShortcutService.isAvailableFor(
                HomeShortcutService.byId(id)!, widget.santriMe))
          HomeShortcutService.byId(id)!,
    ];
    final activeSet = activeItems.map((e) => e.id).toSet();
    final inactiveItems =
        available.where((item) => !activeSet.contains(item.id)).toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 12, 8),
          child: Row(
            children: [
              const Expanded(
                child: MarkazDialogTitle(
                  'Atur pintasan beranda',
                  icon: Icons.tune_rounded,
                ),
              ),
              TextButton(
                onPressed: _resetDefault,
                child: const Text('Reset'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: MarkazColors.ivory,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: MarkazColors.line),
                ),
                child: Text(
                  '4 menu utama (Pendaftaran/Daftar Ulang, Artikel, Jadwal Salat, Kiblat) tetap di atas. Atur isi dan urutan pintasan lainnya di bawah ini.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Pintasan tampil (${activeItems.length})',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (activeItems.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: MarkazColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: MarkazColors.line),
                  ),
                  child: Text(
                    'Belum ada pintasan tambahan. Tambahkan dari daftar menu di bawah bila diperlukan.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              else
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: activeItems.length,
                  onReorder: _reorder,
                  itemBuilder: (_, index) {
                    final item = activeItems[index];
                    final label = HomeShortcutService.resolveLabel(
                        item, widget.santriMe);
                    return Card(
                      key: ValueKey('active_${item.id}'),
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 12),
                        leading: ReorderableDragStartListener(
                          index: index,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.drag_handle_rounded,
                                  color: MarkazColors.muted),
                              const SizedBox(width: 8),
                              Icon(item.icon, color: MarkazColors.ink),
                            ],
                          ),
                        ),
                        title: Text(label),
                        subtitle: Text(
                          item.isSiakad ? 'Menu SIAKAD' : 'Layanan umum',
                          style: const TextStyle(
                              fontSize: 12, color: MarkazColors.muted),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Naikkan urutan $label',
                              onPressed:
                                  index > 0 ? () => _moveUp(index) : null,
                              icon: const Icon(Icons.keyboard_arrow_up_rounded),
                              visualDensity: VisualDensity.compact,
                            ),
                            IconButton(
                              tooltip: 'Turunkan urutan $label',
                              onPressed: index < activeItems.length - 1
                                  ? () => _moveDown(index)
                                  : null,
                              icon:
                                  const Icon(Icons.keyboard_arrow_down_rounded),
                              visualDensity: VisualDensity.compact,
                            ),
                            IconButton(
                              tooltip: 'Hapus $label',
                              onPressed: () => _removeShortcut(item.id),
                              icon: const Icon(
                                Icons.remove_circle_outline_rounded,
                                color: MarkazColors.danger,
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              const SizedBox(height: 16),
              Text(
                'Menu SIAKAD & lainnya (${inactiveItems.length})',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (inactiveItems.isEmpty)
                Text(
                  'Semua pintasan yang tersedia sudah ditampilkan.',
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                for (final item in inactiveItems)
                  Card(
                    key: ValueKey('pool_${item.id}'),
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 12),
                      leading: Icon(item.icon, color: MarkazColors.muted),
                      title: Text(HomeShortcutService.resolveLabel(
                          item, widget.santriMe)),
                      subtitle: Text(
                        item.isSiakad ? 'Menu SIAKAD' : 'Layanan umum',
                        style: const TextStyle(
                            fontSize: 12, color: MarkazColors.muted),
                      ),
                      trailing: IconButton(
                        tooltip:
                            'Tambah ${HomeShortcutService.resolveLabel(item, widget.santriMe)}',
                        onPressed: () => _addShortcut(item.id),
                        icon: const Icon(Icons.add_circle_outline_rounded,
                            color: MarkazColors.ink),
                      ),
                      onTap: () => _addShortcut(item.id),
                    ),
                  ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Batal'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(
                      context,
                      activeItems.map((e) => e.id).toList(),
                    ),
                    child: const Text('Simpan'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
