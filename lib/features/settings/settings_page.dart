import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:take_a_shot_to_3d/app/theme.dart';
import 'package:take_a_shot_to_3d/data/prototype_store.dart';
import 'package:take_a_shot_to_3d/shared/widgets/studio_widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  static const List<(String, String, String)> _licenses = [
    ('TripoSR', 'MIT License', '單張照片轉 3D 生成模型'),
    ('MediaPipe / MagicTouch', 'Apache-2.0', '互動式影像分割'),
    ('ONNX Runtime', 'MIT License', '本機推論執行環境'),
    ('model_viewer_plus', 'Apache-2.0', '3D 模型檢視元件'),
    ('Flutter', 'BSD-3-Clause', '跨平台應用框架'),
    ('Noto Sans TC', 'SIL Open Font License 1.1', '繁體中文字型'),
  ];

  Future<void> _clearAll(BuildContext context) async {
    final store = PrototypeStore.instance;
    final confirmed = await showStudioConfirmDialog(
      context,
      title: '清除所有生成紀錄？',
      message: '將刪除本機的 ${store.items.length} 個項目（含模型與生成紀錄），此動作無法復原。',
      confirmLabel: '全部清除',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    HapticFeedback.mediumImpact();
    store.clearAll();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('已清除所有生成紀錄')));
  }

  Future<void> _showStorageInfo(BuildContext context) async {
    await showStudioSheet<void>(
      context,
      builder: (sheetContext) {
        final store = PrototypeStore.instance;
        return ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final ready = store.readyCount;
            final generating = store.items
                .where((item) => item.status == LibraryStatus.generating)
                .length;
            final failed = store.items
                .where((item) => item.status == LibraryStatus.failed)
                .length;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '本機佔用空間',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.onPaper,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  formatBytes(store.totalBytes),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.onPaperMuted,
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
                      _InfoRow(label: '完成的模型', value: '$ready 個'),
                      const Divider(height: 1, color: AppColors.borderPaper),
                      _InfoRow(label: '生成中', value: '$generating 個'),
                      const Divider(height: 1, color: AppColors.borderPaper),
                      _InfoRow(label: '生成失敗', value: '$failed 個'),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  '模型與紀錄只存在這台裝置；沒有帳號，也沒有雲端備份。',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.onPaperMuted,
                    height: 1.45,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showLicenses(BuildContext context) async {
    await showStudioSheet<void>(
      context,
      builder: (sheetContext) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '開源授權',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppColors.onPaper,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              '這個原型使用以下開源專案與字型。',
              style: TextStyle(fontSize: 12, color: AppColors.onPaperMuted),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.borderPaper),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < _licenses.length; i++) ...[
                    if (i > 0)
                      const Divider(
                        height: 1,
                        indent: 14,
                        color: AppColors.borderPaper,
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _licenses[i].$1,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.onPaper,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _licenses[i].$3,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.onPaperMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _licenses[i].$2,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.orangeDeep,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            SecondaryButton(
              label: '關閉',
              height: 48,
              onTap: () => Navigator.of(sheetContext).pop(),
            ),
          ],
        );
      },
    );
  }

  void _handleThemeChange(BuildContext context, String value) {
    if (value != '淺色') {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('UI 原型先展示 Paper 主題；Ink 與 Auto 將於正式版提供')),
        );
      return;
    }
    HapticFeedback.selectionClick();
    PrototypeStore.instance.setThemeChoice(value);
  }

  @override
  Widget build(BuildContext context) {
    final store = PrototypeStore.instance;
    final topInset = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: AppColors.cream,
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          return Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFF2F1E5), Color(0xFFE6EDDA)],
              ),
            ),
            child: ListView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, topInset + 18, 16, 112),
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'MAKE IT YOURS',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: AppColors.orangeDeep,
                              letterSpacing: 1.7,
                              height: 1.1,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text('設定', style: AppText.pageTitle),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x120B1712),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0x140B1712)),
                      ),
                      child: const Text(
                        'v0.1.0',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: AppColors.forest,
                          height: 1,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _SettingsCard(
                  tabColor: AppColors.orange,
                  title: '生成預設',
                  trailing: '品質與速度',
                  children: [
                    StudioSegmented<String>(
                      options: const [
                        SegOption('FP16', 'FP16 高畫質'),
                        SegOption('INT8', 'INT8 輕量'),
                      ],
                      value: store.precision,
                      height: 38,
                      fontSize: 10.5,
                      onChanged: (value) {
                        HapticFeedback.selectionClick();
                        store.setPrecision(value);
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Text(
                          '解析度',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.forest,
                          ),
                        ),
                        const Spacer(),
                        _ResolutionChips(
                          value: store.resolution,
                          onChanged: (value) {
                            HapticFeedback.selectionClick();
                            store.setResolution(value);
                          },
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _SettingsCard(
                  tabColor: AppColors.mintDeep,
                  title: '外觀',
                  trailing: '主題',
                  children: [
                    _ThemePreviewGrid(
                      value: store.themeChoice,
                      onChanged: (value) => _handleThemeChange(context, value),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _SettingsCard(
                  tabColor: const Color(0xFFC1AE88),
                  title: '資料',
                  trailing: '本機儲存',
                  childPadding: const EdgeInsets.fromLTRB(14, 3, 14, 3),
                  children: [
                    _SettingsRow(
                      title: '本機佔用空間',
                      value:
                          '${store.readyCount} 個 · ${formatBytes(store.totalBytes)}',
                      onTap: () => _showStorageInfo(context),
                    ),
                    const Divider(height: 1, color: Color(0x120B1712)),
                    _SettingsRow(
                      title: '開源授權',
                      value: '${_licenses.length} 項',
                      onTap: () => _showLicenses(context),
                    ),
                    const Divider(height: 1, color: Color(0x120B1712)),
                    _SettingsRow(
                      title: '清除所有生成紀錄',
                      value: '${store.items.length} 個',
                      destructive: true,
                      onTap: () => _clearAll(context),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Center(
                  child: Text(
                    '所有設定即時套用・Take a Shot to 3D v0.1.0',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.onPaperFaint,
                      letterSpacing: 0.2,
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

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.tabColor,
    required this.title,
    required this.trailing,
    required this.children,
    this.childPadding = const EdgeInsets.fromLTRB(14, 0, 14, 14),
  });

  final Color tabColor;
  final String title;
  final String trailing;
  final List<Widget> children;
  final EdgeInsetsGeometry childPadding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xD9FBF8F0),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0x140B1712)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D0B1712),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 18,
                  decoration: BoxDecoration(
                    color: tabColor,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.forest,
                    letterSpacing: -0.2,
                  ),
                ),
                const Spacer(),
                Text(
                  trailing,
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w500,
                    color: Color(0x6B0B1712),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: childPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}

class _ResolutionChips extends StatelessWidget {
  const _ResolutionChips({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    const options = [64, 96, 128, 160];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          PressableScale(
            onTap: () => onChanged(options[i]),
            pressedScale: 0.92,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              width: 34,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: options[i] == value
                    ? AppColors.lime
                    : const Color(0x100B1712),
                borderRadius: BorderRadius.circular(9),
                boxShadow: options[i] == value
                    ? const [
                        BoxShadow(
                          color: Color(0x40D8F25F),
                          blurRadius: 10,
                          offset: Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Text(
                '${options[i]}',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: options[i] == value
                      ? AppColors.forest
                      : AppColors.onPaperMuted,
                  height: 1,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ThemeOption {
  const _ThemeOption(this.value, this.label, this.kind);

  final String value;
  final String label;
  final String kind;
}

class _ThemePreviewGrid extends StatelessWidget {
  const _ThemePreviewGrid({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  static const _options = [
    _ThemeOption('淺色', 'Paper', 'paper'),
    _ThemeOption('深色', 'Ink', 'ink'),
    _ThemeOption('系統', 'Auto', 'auto'),
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < _options.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _ThemePreviewCard(
              option: _options[i],
              active: _options[i].value == value,
              onTap: () => onChanged(_options[i].value),
            ),
          ),
        ],
      ],
    );
  }
}

class _ThemePreviewCard extends StatelessWidget {
  const _ThemePreviewCard({
    required this.option,
    required this.active,
    required this.onTap,
  });

  final _ThemeOption option;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gradient = switch (option.kind) {
      'ink' => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF1B3325), Color(0xFF0B1712)],
      ),
      'auto' => const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        stops: [0, 0.5, 0.5, 1],
        colors: [
          Color(0xFFF3ECDD),
          Color(0xFFF3ECDD),
          Color(0xFF12231B),
          Color(0xFF12231B),
        ],
      ),
      _ => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFCF8EF), Color(0xFFE9E1D1)],
      ),
    };
    final dotColor = option.kind == 'ink' ? AppColors.lime : AppColors.orange;

    return PressableScale(
      onTap: onTap,
      pressedScale: 0.96,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
        decoration: BoxDecoration(
          color: active ? Colors.white : const Color(0x0A0B1712),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: active ? AppColors.forest : const Color(0x120B1712),
          ),
          boxShadow: active
              ? const [
                  BoxShadow(
                    color: Color(0x330B1712),
                    blurRadius: 0,
                    spreadRadius: 1.5,
                  ),
                ]
              : null,
        ),
        child: Column(
          children: [
            Container(
              height: 42,
              decoration: BoxDecoration(
                gradient: gradient,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0x140B1712)),
              ),
              child: Stack(
                children: [
                  Positioned(
                    left: 7,
                    bottom: 7,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: dotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 5),
            Text(
              option.label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: active ? AppColors.forest : const Color(0x9E0B1712),
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.title,
    required this.value,
    this.onTap,
    this.destructive = false,
  });

  final String title;
  final String value;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final titleColor = destructive ? AppColors.orangeDeep : AppColors.forest;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: titleColor,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: destructive
                  ? AppColors.orangeDeep.withValues(alpha: 0.8)
                  : const Color(0x730B1712),
            ),
          ),
          const SizedBox(width: 6),
          Icon(
            Icons.chevron_right_rounded,
            size: 16,
            color: destructive
                ? AppColors.orangeDeep.withValues(alpha: 0.8)
                : const Color(0x590B1712),
          ),
        ],
      ),
    );
    if (onTap == null) return row;
    return PressableScale(onTap: onTap, pressedScale: 0.985, child: row);
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      child: Row(
        children: [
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
