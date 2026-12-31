import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:take_a_shot_to_3d/app/theme.dart';
import 'package:take_a_shot_to_3d/data/prototype_store.dart';
import 'package:take_a_shot_to_3d/features/viewer/viewer_page.dart';
import 'package:take_a_shot_to_3d/shared/widgets/studio_widgets.dart';

enum _LibrarySort { newest, favorite, name }

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.onCapture});

  final VoidCallback onCapture;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  _LibrarySort _sort = _LibrarySort.newest;

  PrototypeStore get _store => PrototypeStore.instance;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<LibraryItem> _visibleItems() {
    final query = _query.trim().toLowerCase();
    final items = _store.items.where((item) {
      if (query.isEmpty) return true;
      return item.name.toLowerCase().contains(query);
    }).toList();
    switch (_sort) {
      case _LibrarySort.newest:
        break;
      case _LibrarySort.favorite:
        final indexed = items.asMap().entries.toList()
          ..sort((a, b) {
            final favCompare = (b.value.favorite ? 1 : 0).compareTo(
              a.value.favorite ? 1 : 0,
            );
            if (favCompare != 0) return favCompare;
            return a.key.compareTo(b.key);
          });
        return indexed.map((entry) => entry.value).toList();
      case _LibrarySort.name:
        items.sort((a, b) => a.name.compareTo(b.name));
        break;
    }
    return items;
  }

  LibraryItem? _featuredItem() {
    for (final item in _store.items) {
      if (item.isReady) return item;
    }
    return null;
  }

  String get _sortLabel => switch (_sort) {
    _LibrarySort.newest => '最新優先',
    _LibrarySort.favorite => '最愛優先',
    _LibrarySort.name => '名稱 A–Z',
  };

  void _openItem(LibraryItem item) {
    if (item.isReady) {
      HapticFeedback.selectionClick();
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ViewerPage(args: ViewerArgs.fromItem(item)),
        ),
      );
      return;
    }
    if (item.status == LibraryStatus.generating) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              '「${item.name}」仍在生成中（${(item.progress * 100).round()}%）',
            ),
          ),
        );
      return;
    }
    _retryFailed(item);
  }

  Future<void> _retryFailed(LibraryItem item) async {
    final confirmed = await showStudioConfirmDialog(
      context,
      title: '重新生成「${item.name}」？',
      message: '上一次生成失敗：${item.failureReason ?? '未知錯誤'}。要重新排入生成佇列嗎？',
      confirmLabel: '重試',
    );
    if (!confirmed || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('原型示意：正式版會重新排入生成佇列')));
  }

  void _deleteWithUndo(LibraryItem item) {
    final index = _store.items.indexWhere((entry) => entry.id == item.id);
    if (index < 0) return;
    HapticFeedback.mediumImpact();
    _store.remove(item.id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('已刪除「${item.name}」'),
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: '復原',
            textColor: AppColors.lime,
            onPressed: () => _store.insertItem(index, item),
          ),
        ),
      );
  }

  Future<void> _chooseSort() async {
    final selected = await showStudioSheet<_LibrarySort>(
      context,
      builder: (sheetContext) {
        const options = [
          (_LibrarySort.newest, '最新優先'),
          (_LibrarySort.favorite, '最愛優先'),
          (_LibrarySort.name, '名稱 A–Z'),
        ];
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '排序方式',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppColors.onPaper,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 12),
            for (final option in options)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: PressableScale(
                  onTap: () => Navigator.of(sheetContext).pop(option.$1),
                  pressedScale: 0.98,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: option.$1 == _sort
                          ? AppColors.forest
                          : AppColors.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: option.$1 == _sort
                            ? AppColors.forest
                            : AppColors.borderPaper,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            option.$2,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: option.$1 == _sort
                                  ? AppColors.onInk
                                  : AppColors.onPaper,
                            ),
                          ),
                        ),
                        if (option.$1 == _sort)
                          const Icon(
                            Icons.check_rounded,
                            size: 19,
                            color: AppColors.lime,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
    if (selected != null && mounted) {
      setState(() => _sort = selected);
    }
  }

  Future<void> _showStorageSheet() async {
    await showStudioSheet<void>(
      context,
      builder: (sheetContext) {
        final store = _store;
        return ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final generatingCount = store.items
                .where((item) => item.status == LibraryStatus.generating)
                .length;
            final failedCount = store.items
                .where((item) => item.status == LibraryStatus.failed)
                .length;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '本機資料',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.onPaper,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.borderPaper),
                  ),
                  child: Column(
                    children: [
                      _StorageRow(
                        icon: Icons.view_in_ar_rounded,
                        label: '已完成的模型',
                        value: '${store.readyCount} 個',
                      ),
                      const Divider(height: 1, color: AppColors.borderPaper),
                      _StorageRow(
                        icon: Icons.autorenew_rounded,
                        label: '生成中',
                        value: '$generatingCount 個',
                      ),
                      const Divider(height: 1, color: AppColors.borderPaper),
                      _StorageRow(
                        icon: Icons.error_outline_rounded,
                        label: '生成失敗',
                        value: '$failedCount 個',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '沒有帳號、沒有雲端同步；資料只存在這台裝置。',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.onPaperMuted,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    final topInset = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: AppColors.cream,
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final items = _visibleItems();
          final hasAnyItems = store.items.isNotEmpty;
          final featured = _featuredItem();
          return Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFF8F4E9), Color(0xFFF1EBDD)],
              ),
            ),
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(18, topInset + 20, 18, 0),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'YOUR MODELS',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.orangeDeep,
                                  letterSpacing: 1.7,
                                  height: 1.1,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(text: '收藏庫'),
                                    TextSpan(
                                      text: '.',
                                      style: TextStyle(color: AppColors.orange),
                                    ),
                                  ],
                                ),
                                style: AppText.pageTitle,
                              ),
                            ],
                          ),
                        ),
                        PressableScale(
                          onTap: widget.onCapture,
                          pressedScale: 0.92,
                          child: Semantics(
                            button: true,
                            label: '拍攝新模型',
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.forest,
                                boxShadow: [
                                  BoxShadow(
                                    color: Color(0x330B1712),
                                    blurRadius: 20,
                                    offset: Offset(0, 10),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.add_rounded,
                                size: 22,
                                color: AppColors.lime,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (hasAnyItems) ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    sliver: SliverToBoxAdapter(
                      child: Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: const Color(0x0E0B1712),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: const Color(0x120B1712)),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.search_rounded,
                              size: 16,
                              color: Color(0x8C0B1712),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _searchController,
                                onChanged: (value) =>
                                    setState(() => _query = value),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.onPaper,
                                ),
                                cursorColor: AppColors.orange,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  border: InputBorder.none,
                                  hintText: '搜尋模型名稱',
                                  hintStyle: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w400,
                                    color: Color(0x730B1712),
                                  ),
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            ),
                            if (_query.isNotEmpty)
                              PressableScale(
                                onTap: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                    color: AppColors.onPaperMuted,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (featured != null)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                      sliver: SliverToBoxAdapter(
                        child: _FeaturedCard(
                          item: featured,
                          onTap: () => _openItem(featured),
                          onDelete: () => _deleteWithUndo(featured),
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
                    sliver: SliverToBoxAdapter(
                      child: Row(
                        children: [
                          const Text(
                            '全部模型',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.forest,
                            ),
                          ),
                          const Spacer(),
                          PressableScale(
                            onTap: _chooseSort,
                            pressedScale: 0.96,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${store.items.length} 個模型 · $_sortLabel',
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.onPaperMuted,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                const Icon(
                                  Icons.expand_more_rounded,
                                  size: 15,
                                  color: AppColors.onPaperMuted,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (!hasAnyItems)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _EmptyLibrary(onCapture: widget.onCapture),
                  )
                else if (items.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _NoSearchResult(
                      query: _query,
                      onClear: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList.builder(
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _LibraryCard(
                            key: ValueKey<String>(item.id),
                            item: item,
                            onTap: () => _openItem(item),
                            onLongPress: () => _deleteWithUndo(item),
                            onDelete: () => _deleteWithUndo(item),
                            onToggleFavorite: () {
                              HapticFeedback.selectionClick();
                              store.toggleFavorite(item.id);
                            },
                          ),
                        );
                      },
                    ),
                  ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 112),
                    child: Center(
                      child: PressableScale(
                        onTap: _showStorageSheet,
                        pressedScale: 0.97,
                        child: const Text(
                          '所有模型都存在本機・沒有雲端',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w500,
                            color: Color(0x7A0B1712),
                            letterSpacing: 0.2,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FeaturedCard extends StatelessWidget {
  const _FeaturedCard({
    required this.item,
    required this.onTap,
    required this.onDelete,
  });

  final LibraryItem item;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final art = item.id == 'dog-128'
        ? 'assets/images/dog_subject.png'
        : item.thumbAsset;
    return PressableScale(
      onTap: onTap,
      pressedScale: 0.985,
      child: Container(
        height: 186,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          color: AppColors.forest,
          boxShadow: const [
            BoxShadow(
              color: Color(0x400B1712),
              blurRadius: 34,
              offset: Offset(0, 18),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Stack(
            children: [
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF1A2F22), Color(0xFF0B1712)],
                    ),
                  ),
                ),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(0.72, -0.35),
                      radius: 0.8,
                      colors: [Color(0x29D8F25F), Color(0x00D8F25F)],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 18,
                top: 17,
                bottom: 16,
                right: 148,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.lime,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'LATEST · 3D',
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.forest,
                          letterSpacing: 0.6,
                          height: 1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w800,
                        color: AppColors.cream,
                        letterSpacing: -1,
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${item.timeLabel} · ${formatBytes(item.bytes)}\n${(item.triangles / 1000).toStringAsFixed(1)}k 面 · 即時可轉',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w500,
                        color: Color(0x9EF5F1E6),
                        height: 1.45,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: AppColors.lime,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '檢視模型',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppColors.forest,
                            ),
                          ),
                          SizedBox(width: 6),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 13,
                            color: AppColors.forest,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                right: -8,
                bottom: -4,
                width: 172,
                height: 170,
                child: Stack(
                  children: [
                    Positioned(
                      right: 6,
                      top: 8,
                      child: Container(
                        width: 132,
                        height: 132,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.orangeHot,
                          boxShadow: [
                            BoxShadow(color: Color(0x66C9552E), blurRadius: 52),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      right: 4,
                      bottom: -8,
                      width: 162,
                      height: 162,
                      child: Transform.rotate(
                        angle: -0.12,
                        child: item.sourceBytes != null
                            ? ClipOval(
                                child: Image.memory(
                                  item.sourceBytes!,
                                  fit: BoxFit.cover,
                                ),
                              )
                            : art == null
                            ? const SizedBox.shrink()
                            : item.id == 'dog-128'
                            ? Image.asset(art, fit: BoxFit.contain)
                            : ClipOval(
                                child: Image.asset(art, fit: BoxFit.cover),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                right: 12,
                bottom: 12,
                child: _LibraryActionButton(
                  icon: Icons.delete_outline_rounded,
                  color: AppColors.cream,
                  background: const Color(0x66040A07),
                  label: '刪除 ${item.name}',
                  onTap: onDelete,
                ),
              ),
              Positioned(
                right: 12,
                top: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x2EF5F1E6),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0x2EF5F1E6)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _Dot(),
                      SizedBox(width: 5),
                      Text(
                        '98% 完成',
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.cream,
                          height: 1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 5,
      height: 5,
      decoration: const BoxDecoration(
        color: AppColors.lime,
        shape: BoxShape.circle,
      ),
    );
  }
}

class _StorageRow extends StatelessWidget {
  const _StorageRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.orange),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.onPaperMuted,
              ),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.onPaper,
            ),
          ),
        ],
      ),
    );
  }
}

class _LibraryCard extends StatelessWidget {
  const _LibraryCard({
    super.key,
    required this.item,
    required this.onTap,
    required this.onLongPress,
    required this.onDelete,
    required this.onToggleFavorite,
  });

  final LibraryItem item;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onDelete;
  final VoidCallback onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final ready = item.status == LibraryStatus.ready;
    final generating = item.status == LibraryStatus.generating;
    final failed = item.status == LibraryStatus.failed;
    final subtitle = ready
        ? '${item.timeLabel} · ${item.sizeLabel}'
        : generating
        ? '生成中 ${(item.progress * 100).round()}%'
        : item.failureReason ?? '生成失敗';

    return PressableScale(
      onTap: onTap,
      onLongPress: onLongPress,
      pressedScale: 0.98,
      child: Container(
        padding: const EdgeInsets.fromLTRB(9, 9, 10, 9),
        decoration: BoxDecoration(
          color: const Color(0xA6FFFFFF),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0x120B1712)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0A0B1712),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                width: 58,
                height: 58,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (ready && item.sourceBytes != null)
                      Image.memory(item.sourceBytes!, fit: BoxFit.cover)
                    else if (ready && item.thumbAsset != null)
                      Image.asset(item.thumbAsset!, fit: BoxFit.cover)
                    else if (item.sourceBytes != null)
                      ImageFiltered(
                        imageFilter: ImageFilter.blur(
                          sigmaX: generating ? 6 : 2,
                          sigmaY: generating ? 6 : 2,
                        ),
                        child: ColorFiltered(
                          colorFilter: ColorFilter.mode(
                            generating
                                ? const Color(0x990B1712)
                                : const Color(0xBFE6DDCC),
                            BlendMode.multiply,
                          ),
                          child: Image.memory(
                            item.sourceBytes!,
                            fit: BoxFit.cover,
                          ),
                        ),
                      )
                    else if (item.sourceAsset != null)
                      ImageFiltered(
                        imageFilter: ImageFilter.blur(
                          sigmaX: generating ? 6 : 2,
                          sigmaY: generating ? 6 : 2,
                        ),
                        child: ColorFiltered(
                          colorFilter: ColorFilter.mode(
                            generating
                                ? const Color(0x990B1712)
                                : const Color(0xBFE6DDCC),
                            BlendMode.multiply,
                          ),
                          child: Image.asset(
                            item.sourceAsset!,
                            fit: BoxFit.cover,
                          ),
                        ),
                      )
                    else
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [AppColors.mint, Color(0xFFBFE0C8)],
                          ),
                        ),
                      ),
                    if (generating) ...[
                      const ColoredBox(color: Color(0x590B1712)),
                      Center(
                        child: Text(
                          '${(item.progress * 100).round()}%',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.lime,
                            height: 1,
                          ),
                        ),
                      ),
                    ],
                    if (failed)
                      const Center(
                        child: Icon(
                          Icons.broken_image_outlined,
                          size: 23,
                          color: AppColors.orangeDeep,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.onPaper,
                      letterSpacing: -0.2,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: failed ? FontWeight.w600 : FontWeight.w500,
                      color: failed
                          ? AppColors.orangeDeep
                          : const Color(0x7A0B1712),
                      height: 1.25,
                    ),
                  ),
                  if (generating) ...[
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: Container(
                        width: 68,
                        height: 4,
                        color: const Color(0x1A0B1712),
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: item.progress.clamp(0.0, 1.0),
                          child: Container(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [AppColors.lime, AppColors.orangeHot],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _MiniTag(
                  label: ready ? '3D' : (generating ? '生成中' : '重試'),
                  danger: failed,
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (ready) ...[
                      _LibraryActionButton(
                        icon: item.favorite
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: item.favorite
                            ? AppColors.orange
                            : AppColors.onPaperFaint,
                        label: item.favorite ? '取消最愛' : '加入最愛',
                        onTap: onToggleFavorite,
                      ),
                      const SizedBox(width: 2),
                    ],
                    _LibraryActionButton(
                      icon: Icons.delete_outline_rounded,
                      color: AppColors.orangeDeep,
                      background: const Color(0x1FC9552E),
                      label: '刪除 ${item.name}',
                      onTap: onDelete,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LibraryActionButton extends StatelessWidget {
  const _LibraryActionButton({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
    this.background,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: PressableScale(
          onTap: onTap,
          pressedScale: 0.86,
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: background ?? const Color(0x00000000),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 16, color: color),
          ),
        ),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.label, this.danger = false});

  final String label;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: danger ? const Color(0x24C9552E) : AppColors.cream2,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 8.5,
          fontWeight: FontWeight.w800,
          color: danger ? AppColors.orangeDeep : AppColors.forest,
          height: 1,
        ),
      ),
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary({required this.onCapture});

  final VoidCallback onCapture;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(36, 20, 36, 80),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 108,
              height: 108,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(34),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.forest3, AppColors.forest],
                ),
                border: Border.all(color: AppColors.borderDark),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x400B1712),
                    blurRadius: 32,
                    offset: Offset(0, 14),
                  ),
                ],
              ),
              child: const Icon(
                Icons.view_in_ar_rounded,
                size: 42,
                color: AppColors.lime,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              '還沒有 3D 模型',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: AppColors.onPaper,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 7),
            const Text(
              '拍一張照片，把身邊的物件\n變成真的 3D 模型。',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.onPaperMuted,
                height: 1.55,
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: 200,
              child: PrimaryButton(
                label: '去拍攝',
                trailing: const FusionArrowDisc(),
                onTap: onCapture,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoSearchResult extends StatelessWidget {
  const _NoSearchResult({required this.query, required this.onClear});

  final String query;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(36, 20, 36, 80),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 74,
              height: 74,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.cream2,
                border: Border.all(color: AppColors.borderPaper),
              ),
              child: const Icon(
                Icons.search_off_rounded,
                size: 31,
                color: AppColors.onPaperMuted,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              '找不到符合的模型',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.onPaper,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '「$query」沒有符合的搜尋結果',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.onPaperMuted,
              ),
            ),
            const SizedBox(height: 18),
            SecondaryButton(
              label: '清除搜尋',
              icon: Icons.close_rounded,
              height: 44,
              onTap: onClear,
            ),
          ],
        ),
      ),
    );
  }
}
