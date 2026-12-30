import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'package:take_a_shot_to_3d/app/theme.dart';

class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.pressedScale = 0.96,
    this.behavior = HitTestBehavior.opaque,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double pressedScale;
  final HitTestBehavior behavior;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return GestureDetector(
      behavior: widget.behavior,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.radius = 24,
    this.blur = 0,
    this.color,
    this.gradient,
    this.borderColor = AppColors.borderDark,
    this.width,
    this.height,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double blur;
  final Color? color;
  final Gradient? gradient;
  final Color borderColor;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    Widget content = DecoratedBox(
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? AppColors.glassDark) : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor),
      ),
      child: Padding(padding: padding, child: child),
    );
    if (blur > 0) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: content,
        ),
      );
    }
    if (width != null || height != null) {
      content = SizedBox(width: width, height: height, child: content);
    }
    return content;
  }
}

enum CircleTone { glass, paper, ink, terracotta }

class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.size = 44,
    this.active = false,
    this.iconColor,
    this.iconSize = 20,
    this.background,
    this.borderColor,
    this.semanticLabel,
    this.tone = CircleTone.glass,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final bool active;
  final Color? iconColor;
  final double iconSize;
  final Color? background;
  final Color? borderColor;
  final String? semanticLabel;
  final CircleTone tone;

  @override
  Widget build(BuildContext context) {
    late Color resolvedBackground;
    late Color resolvedForeground;
    late Color resolvedBorder;
    switch (tone) {
      case CircleTone.glass:
        resolvedBackground = const Color(0x24F5F1E6);
        resolvedForeground = AppColors.onInk;
        resolvedBorder = const Color(0x38F5F1E6);
      case CircleTone.paper:
        resolvedBackground = AppColors.card;
        resolvedForeground = AppColors.onPaper;
        resolvedBorder = AppColors.borderPaper;
      case CircleTone.ink:
        resolvedBackground = AppColors.forest;
        resolvedForeground = AppColors.lime;
        resolvedBorder = AppColors.forest;
      case CircleTone.terracotta:
        resolvedBackground = AppColors.orangeHot;
        resolvedForeground = AppColors.onInk;
        resolvedBorder = AppColors.orangeHot;
    }
    if (active) {
      resolvedBackground = AppColors.orangeHot;
      resolvedForeground = AppColors.onInk;
      resolvedBorder = AppColors.orangeHot;
    }
    if (background != null) resolvedBackground = background!;
    if (borderColor != null) resolvedBorder = borderColor!;
    if (iconColor != null) resolvedForeground = iconColor!;

    final button = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: resolvedBackground,
        border: Border.all(color: resolvedBorder),
        boxShadow: [
          BoxShadow(
            color: active
                ? AppColors.orangeHot.withValues(alpha: 0.38)
                : const Color(0x40040A07),
            blurRadius: active ? 22 : 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Icon(icon, size: iconSize, color: resolvedForeground),
    );
    final wrapped = PressableScale(onTap: onTap, child: button);
    if (semanticLabel != null) {
      return Semantics(button: true, label: semanticLabel, child: wrapped);
    }
    return wrapped;
  }
}

class FusionArrowDisc extends StatelessWidget {
  const FusionArrowDisc({super.key, this.size = 26});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: AppColors.lime,
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.arrow_forward_rounded,
        size: size * 0.58,
        color: AppColors.forest,
      ),
    );
  }
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.height = 54,
    this.radius = 999,
    this.trailing,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final double height;
  final double radius;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final content = Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: enabled ? AppColors.forest : AppColors.paperDim,
        border: Border.all(
          color: enabled ? AppColors.forest : AppColors.borderPaper,
        ),
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: AppColors.forest.withValues(alpha: 0.28),
                  blurRadius: 24,
                  offset: const Offset(0, 12),
                ),
              ]
            : null,
      ),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 18,
                color: enabled ? AppColors.lime : AppColors.onPaperFaint,
              ),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: enabled ? AppColors.onInk : AppColors.onPaperFaint,
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 10),
              Opacity(opacity: enabled ? 1 : 0.45, child: trailing!),
            ],
          ],
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      child: PressableScale(onTap: onTap, pressedScale: 0.97, child: content),
    );
  }
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.height = 50,
    this.radius = 999,
    this.color,
    this.textColor,
    this.borderColor,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final double height;
  final double radius;
  final Color? color;
  final Color? textColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final foreground = enabled
        ? (textColor ?? AppColors.onPaper)
        : AppColors.onPaperFaint;
    final content = Container(
      height: height,
      decoration: BoxDecoration(
        color: color ?? AppColors.card,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? AppColors.borderPaperStrong),
      ),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: foreground),
              const SizedBox(width: 7),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: foreground,
              ),
            ),
          ],
        ),
      ),
    );
    return PressableScale(onTap: onTap, child: content);
  }
}

class StudioChip extends StatelessWidget {
  const StudioChip({
    super.key,
    required this.label,
    this.icon,
    this.highlight = false,
    this.onDark = false,
    this.color,
    this.textColor,
    this.iconColor,
    this.fontSize = 11,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
    this.radius = 999,
    this.borderColor,
  });

  final String label;
  final IconData? icon;
  final bool highlight;
  final bool onDark;
  final Color? color;
  final Color? textColor;
  final Color? iconColor;
  final double fontSize;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final Color resolvedText;
    final Color resolvedIcon;
    final Color resolvedColor;
    final Color resolvedBorder;
    if (highlight) {
      resolvedText = textColor ?? AppColors.forest;
      resolvedIcon = iconColor ?? AppColors.forest;
      resolvedColor = color ?? AppColors.lime;
      resolvedBorder = borderColor ?? AppColors.lime;
    } else if (onDark) {
      resolvedText = textColor ?? AppColors.onInk;
      resolvedIcon = iconColor ?? AppColors.onInkMuted;
      resolvedColor = color ?? const Color(0x1FF5F1E6);
      resolvedBorder = borderColor ?? const Color(0x38F5F1E6);
    } else {
      resolvedText = textColor ?? AppColors.onPaper;
      resolvedIcon = iconColor ?? AppColors.onPaperMuted;
      resolvedColor = color ?? const Color(0x140B1712);
      resolvedBorder = borderColor ?? AppColors.borderPaper;
    }
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: resolvedColor,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: resolvedBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: fontSize + 2, color: resolvedIcon),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              color: resolvedText,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

class SegOption<T> {
  const SegOption(this.value, this.label);

  final T value;
  final String label;
}

class StudioSegmented<T> extends StatelessWidget {
  const StudioSegmented({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.height = 40,
    this.expand = true,
    this.fontSize = 12.5,
  });

  final List<SegOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;
  final double height;
  final bool expand;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final children = options.map((option) {
      final selected = option.value == value;
      final item = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(option.value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          height: height - 8,
          padding: expand
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.forest : Colors.transparent,
            borderRadius: BorderRadius.circular(height),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: AppColors.forest.withValues(alpha: 0.2),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (selected) ...[
                Container(
                  width: 5,
                  height: 5,
                  decoration: const BoxDecoration(
                    color: AppColors.lime,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                option.label,
                style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? AppColors.onInk : AppColors.onPaperMuted,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      );
      return expand ? Expanded(child: item) : item;
    }).toList();

    return Container(
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0x140B1712),
        borderRadius: BorderRadius.circular(height),
        border: Border.all(color: AppColors.borderPaper),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: children,
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 12, 6, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: AppColors.onPaperMuted,
                letterSpacing: 1.5,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// 迷你四角取景框，用於拍攝頁的相機預覽示意。
class ViewfinderCornersPainter extends CustomPainter {
  const ViewfinderCornersPainter({this.color = const Color(0xCCF4EFE2)});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    const arm = 26.0;
    const r = 16.0;
    final w = size.width;
    final h = size.height;

    void corner(Offset origin, double sx, double sy) {
      final path = Path()
        ..moveTo(origin.dx + sx * arm, origin.dy)
        ..lineTo(origin.dx + sx * r, origin.dy)
        ..quadraticBezierTo(origin.dx, origin.dy, origin.dx, origin.dy + sy * r)
        ..lineTo(origin.dx, origin.dy + sy * arm);
      canvas.drawPath(path, paint);
    }

    corner(Offset.zero, 1, 1);
    corner(Offset(w, 0), -1, 1);
    corner(Offset(0, h), 1, -1);
    corner(Offset(w, h), -1, -1);
  }

  @override
  bool shouldRepaint(covariant ViewfinderCornersPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// 暖紙質底部抽屜，統一所有 sheet 的視覺語彙。
Future<T?> showStudioSheet<T>(
  BuildContext context, {
  required Widget Function(BuildContext sheetContext) builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0xB3070D0A),
    builder: (sheetContext) {
      final bottomInset = MediaQuery.paddingOf(sheetContext).bottom;
      return Container(
        decoration: const BoxDecoration(
          color: AppColors.paper,
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
          border: Border(top: BorderSide(color: AppColors.borderPaper)),
          boxShadow: [
            BoxShadow(
              color: Color(0x73070D0A),
              blurRadius: 44,
              offset: Offset(0, -12),
            ),
          ],
        ),
        padding: EdgeInsets.fromLTRB(20, 10, 20, 18 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: AppColors.onPaper.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Flexible(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Builder(builder: builder),
              ),
            ),
          ],
        ),
      );
    },
  );
}

Future<bool> showStudioConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = '確定',
  String cancelLabel = '取消',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return Dialog(
        backgroundColor: AppColors.paper,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 26),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: const BorderSide(color: AppColors.borderPaper),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onPaper,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w400,
                  color: AppColors.onPaperMuted,
                  height: 1.55,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: SecondaryButton(
                      label: cancelLabel,
                      height: 48,
                      onTap: () => Navigator.of(dialogContext).pop(false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PressableScale(
                      onTap: () => Navigator.of(dialogContext).pop(true),
                      child: Container(
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: destructive
                              ? AppColors.terracotta
                              : AppColors.ink,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          confirmLabel,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.onInk,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
  return result ?? false;
}
