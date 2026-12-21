import 'package:flutter/material.dart';

/// Design tokens for CLAVIS desktop client.
class ClavisTheme {
  static const Color sidebar = Color(0xFF171717);
  static const Color bg = Color(0xFF212121);
  static const Color fg = Color(0xFFE5E5E5);
  static const double sidebarWidth = 222;
  static const double titleBarHeight = 48;

  /// Helper for color-mix(in srgb, var(--fg) percent%, var(--bg))
  static Color mix(double fgPercent) {
    return Color.lerp(bg, fg, fgPercent / 100.0)!;
  }

  static const Color surface1 = Color(0xFF282828);
  static const Color surface2 = Color(0xFF303030);
  static const Color surface3 = Color(0xFF353535);
  static const Color border = Color(0xFF414141);
  static const Color text1 = fg;
  static const Color text2 = Color(0xFFB7B7B7);
  static const Color text3 = Color(0xFFA5A5A5);

  // Radii
  static const double radiusInput = 8.0;   // buttons & inputs
  static const double radiusCard = 12.0;   // cards, modals, sheets
  static const BorderRadius radiusSm = BorderRadius.all(Radius.circular(radiusInput));
  static const BorderRadius radiusLg = BorderRadius.all(Radius.circular(radiusCard));

  // Heights
  static const double controlHeight = 32.0; // uniform height for buttons, fields, rows

  // Spacing: strictly 4, 8, 12, 16, 24 px
  static const double space4 = 4.0;
  static const double space8 = 8.0;
  static const double space12 = 12.0;
  static const double space16 = 16.0;
  static const double space24 = 24.0;

  // Transitions
  static const Duration animDuration = Duration(milliseconds: 140);
  static const Curve animCurve = Curves.easeOutCubic;

  // Typography styles
  static const String fontFamily = 'Segoe UI';
  static const String fontMono = 'Consolas';

  static const TextStyle captionCaps = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.3,
    color: text3,
    fontFamily: fontFamily,
  );

  static const TextStyle body = TextStyle(
    fontSize: 13,
    color: text1,
    fontFamily: fontFamily,
  );

  static TextStyle bodyMuted = TextStyle(
    fontSize: 13,
    color: text2,
    fontFamily: fontFamily,
  );

  static TextStyle smallMuted = TextStyle(
    fontSize: 12,
    color: text2,
    fontFamily: fontFamily,
  );

  static TextStyle mono = const TextStyle(
    fontSize: 12,
    color: text1,
    fontFamily: fontMono,
  );
}

/// Primary button:
/// Background: --fg (#e5e5e5)
/// Text: --bg (#212121), bold
/// Height: 32px, Radius: 8px
/// Strictly ONE primary action per screen.
class ClavisPrimaryButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final String? shortcutHint;
  final VoidCallback? onTap;
  final double? width;

  const ClavisPrimaryButton({
    super.key,
    required this.label,
    this.onTap,
    this.icon,
    this.shortcutHint,
    this.width,
  });

  @override
  State<ClavisPrimaryButton> createState() => _ClavisPrimaryButtonState();
}

class _ClavisPrimaryButtonState extends State<ClavisPrimaryButton> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return MouseRegion(
      onEnter: enabled ? (_) => setState(() => _isHovered = true) : null,
      onExit: enabled ? (_) => setState(() {
        _isHovered = false;
        _isPressed = false;
      }) : null,
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _isPressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _isPressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _isPressed = false) : null,
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _isPressed ? 0.98 : 1.0,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: ClavisTheme.animDuration,
            curve: ClavisTheme.animCurve,
            height: ClavisTheme.controlHeight,
            width: widget.width,
            padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space12),
            decoration: BoxDecoration(
              color: !enabled
                  ? ClavisTheme.surface3
                  : (_isPressed
                      ? ClavisTheme.mix(85)
                      : (_isHovered ? Colors.white : ClavisTheme.fg)),
              borderRadius: ClavisTheme.radiusSm,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.icon != null) ...[
                  Icon(
                    widget.icon,
                    size: 14,
                    color: !enabled ? ClavisTheme.text3 : ClavisTheme.bg,
                  ),
                  const SizedBox(width: ClavisTheme.space8),
                ],
                Flexible(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: !enabled ? ClavisTheme.text3 : ClavisTheme.bg,
                      fontFamily: ClavisTheme.fontFamily,
                    ),
                  ),
                ),
                if (widget.shortcutHint != null) ...[
                  const SizedBox(width: ClavisTheme.space8),
                  Text(
                    widget.shortcutHint!,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: !enabled
                          ? ClavisTheme.text3.withValues(alpha: 0.60)
                          : ClavisTheme.bg.withValues(alpha: 0.60),
                      fontFamily: ClavisTheme.fontMono,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Secondary button:
/// Transparent background, border --border, text --text-1, hover --surface-2
class ClavisSecondaryButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final double? width;

  const ClavisSecondaryButton({
    super.key,
    required this.label,
    this.onTap,
    this.icon,
    this.width,
  });

  @override
  State<ClavisSecondaryButton> createState() => _ClavisSecondaryButtonState();
}

class _ClavisSecondaryButtonState extends State<ClavisSecondaryButton> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return MouseRegion(
      onEnter: enabled ? (_) => setState(() => _isHovered = true) : null,
      onExit: enabled ? (_) => setState(() {
        _isHovered = false;
        _isPressed = false;
      }) : null,
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _isPressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _isPressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _isPressed = false) : null,
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _isPressed ? 0.98 : 1.0,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: ClavisTheme.animDuration,
            curve: ClavisTheme.animCurve,
            height: ClavisTheme.controlHeight,
            width: widget.width,
            padding: const EdgeInsets.symmetric(horizontal: ClavisTheme.space12),
            decoration: BoxDecoration(
              color: !enabled
                  ? Colors.transparent
                  : (_isPressed
                      ? ClavisTheme.surface3
                      : (_isHovered ? ClavisTheme.surface2 : Colors.transparent)),
              borderRadius: ClavisTheme.radiusSm,
              border: Border.all(
                color: !enabled
                    ? ClavisTheme.border.withValues(alpha: 0.5)
                    : (_isHovered ? ClavisTheme.text2 : ClavisTheme.border),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.icon != null) ...[
                  Icon(
                    widget.icon,
                    size: 14,
                    color: !enabled ? ClavisTheme.text3 : ClavisTheme.text1,
                  ),
                  const SizedBox(width: ClavisTheme.space8),
                ],
                Flexible(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: !enabled ? ClavisTheme.text3 : ClavisTheme.text1,
                      fontFamily: ClavisTheme.fontFamily,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tertiary button:
/// Text only --text-2, hover --text-1
class ClavisTertiaryButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onTap;

  const ClavisTertiaryButton({
    super.key,
    this.label = '',
    required this.onTap,
    this.icon,
  });

  @override
  State<ClavisTertiaryButton> createState() => _ClavisTertiaryButtonState();
}

class _ClavisTertiaryButtonState extends State<ClavisTertiaryButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final hasLabel = widget.label.isNotEmpty;
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: ClavisTheme.animDuration,
          curve: ClavisTheme.animCurve,
          height: ClavisTheme.controlHeight,
          padding: EdgeInsets.symmetric(
            horizontal: hasLabel ? ClavisTheme.space12 : ClavisTheme.space8,
          ),
          decoration: BoxDecoration(
            color: _isHovered ? ClavisTheme.surface2 : Colors.transparent,
            borderRadius: ClavisTheme.radiusSm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null)
                Icon(
                  widget.icon,
                  size: 14,
                  color: _isHovered ? ClavisTheme.text1 : ClavisTheme.text2,
                ),
              if (widget.icon != null && hasLabel)
                const SizedBox(width: ClavisTheme.space8),
              if (hasLabel)
                Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: _isHovered ? ClavisTheme.text1 : ClavisTheme.text2,
                    fontFamily: ClavisTheme.fontFamily,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Numeric count badge for sidebar navigation items.
class ClavisBadge extends StatelessWidget {
  final String text;
  final bool isSelected;

  const ClavisBadge({
    super.key,
    required this.text,
    this.isSelected = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: isSelected ? ClavisTheme.surface3 : ClavisTheme.surface2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isSelected ? ClavisTheme.border : Colors.transparent,
          width: 0.8,
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: isSelected ? ClavisTheme.text1 : ClavisTheme.text3,
          fontFamily: ClavisTheme.fontMono,
        ),
      ),
    );
  }
}

/// Strict colorless status indicator:
/// ● connected
/// ○ disconnected
/// ▲ error (+ text)
/// Pulsing dot for connecting
enum ClavisHostStatus { connected, disconnected, connecting, error }

class ClavisStatusDot extends StatefulWidget {
  final ClavisHostStatus status;

  const ClavisStatusDot({super.key, required this.status});

  @override
  State<ClavisStatusDot> createState() => _ClavisStatusDotState();
}

class _ClavisStatusDotState extends State<ClavisStatusDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  late final Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _pulseAnimation = Tween<double>(begin: 0.3, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeInOut),
    );

    if (widget.status == ClavisHostStatus.connecting) {
      _animController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(ClavisStatusDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.status == ClavisHostStatus.connecting &&
        !_animController.isAnimating) {
      _animController.repeat(reverse: true);
    } else if (widget.status != ClavisHostStatus.connecting &&
        _animController.isAnimating) {
      _animController.stop();
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    switch (widget.status) {
      case ClavisHostStatus.connected:
        // ● connected (filled circle)
        return Container(
          width: 7,
          height: 7,
          decoration: const BoxDecoration(
            color: ClavisTheme.text1,
            shape: BoxShape.circle,
          ),
        );
      case ClavisHostStatus.connecting:
        // Pulsing circle
        return AnimatedBuilder(
          animation: _pulseAnimation,
          builder: (context, _) {
            return Opacity(
              opacity: _pulseAnimation.value,
              child: Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  color: ClavisTheme.text1,
                  shape: BoxShape.circle,
                ),
              ),
            );
          },
        );
      case ClavisHostStatus.error:
        // ▲ error (monochrome triangle)
        return Text(
          '▲',
          style: TextStyle(
            fontSize: 9,
            color: ClavisTheme.text1,
            fontWeight: FontWeight.bold,
          ),
        );
      case ClavisHostStatus.disconnected:
        // ○ disconnected (hollow circle)
        return Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: ClavisTheme.text3, width: 1.3),
          ),
        );
    }
  }
}
