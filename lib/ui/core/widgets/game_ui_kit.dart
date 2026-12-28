import 'package:flutter/material.dart';

import '../app_theme.dart';

enum GameButtonVariant {
  primary,
  emerald,
  amber,
  secondary,
  danger,
}

/// Layered frosted-navy surface panel with subtle gradient and luminous border.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.borderRadius = 22,
    this.accentColor,
    this.highlighted = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color? accentColor;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final borderAccent = accentColor ?? AppTheme.goldLight;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: highlighted
              ? <Color>[
                  const Color(0xFF193258),
                  const Color(0xFF11223D),
                ]
              : <Color>[
                  const Color(0xF215243D),
                  const Color(0xF50E192B),
                ],
        ),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: borderAccent.withValues(alpha: highlighted ? 0.55 : 0.24),
          width: highlighted ? 1.5 : 1.1,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.36),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
          if (highlighted)
            BoxShadow(
              color: borderAccent.withValues(alpha: 0.14),
              blurRadius: 18,
              spreadRadius: 1,
            ),
        ],
      ),
      child: child,
    );
  }
}

/// Tactile console-inspired beveled 3D Switch button built on [ButtonStyleButton]
/// for full accessibility, keyboard focus, ripple feedback, and test compatibility.
class GameActionButton extends StatefulWidget {
  const GameActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = GameButtonVariant.primary,
    this.badgeText,
    this.compact = false,
    this.expand = false,
    this.tooltip,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final GameButtonVariant variant;
  final String? badgeText;
  final bool compact;
  final bool expand;
  final String? tooltip;

  @override
  State<GameActionButton> createState() => _GameActionButtonState();
}

class _GameActionButtonState extends State<GameActionButton> {
  final WidgetStatesController _states = WidgetStatesController();
  bool _pressed = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _states.addListener(_onStatesChanged);
  }

  void _onStatesChanged() {
    if (!mounted) return;
    final nextPressed = _states.value.contains(WidgetState.pressed);
    final nextHovered = _states.value.contains(WidgetState.hovered);
    if (nextPressed != _pressed || nextHovered != _hovered) {
      setState(() {
        _pressed = nextPressed;
        _hovered = nextHovered;
      });
    }
  }

  @override
  void dispose() {
    _states.removeListener(_onStatesChanged);
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final radius = widget.compact ? 14.0 : 17.0;
    final verticalPad = widget.compact ? 10.0 : 13.5;
    final horizontalPad = widget.compact ? 12.0 : 18.0;

    final (
      Color bg,
      Color fg,
      Color rim,
      bool isFilled,
    ) = switch (widget.variant) {
      GameButtonVariant.primary => (
          AppTheme.gold,
          const Color(0xFF041322),
          const Color(0xFF0369A1),
          true,
        ),
      GameButtonVariant.emerald => (
          AppTheme.emeraldLight,
          const Color(0xFF031C14),
          const Color(0xFF047857),
          true,
        ),
      GameButtonVariant.amber => (
          AppTheme.amberLight,
          const Color(0xFF1F1100),
          const Color(0xFFB45309),
          true,
        ),
      GameButtonVariant.secondary => (
          AppTheme.surfaceElevated,
          AppTheme.ivory,
          AppTheme.gold,
          false,
        ),
      GameButtonVariant.danger => (
          const Color(0xFF2D141C),
          const Color(0xFFFCA5A5),
          AppTheme.danger,
          false,
        ),
    };

    final topColor = isFilled
        ? Color.lerp(bg, Colors.white, _hovered ? 0.24 : 0.16)!
        : Color.lerp(bg, Colors.white, _hovered ? 0.10 : 0.05)!;
    final bottomColor = isFilled
        ? Color.lerp(bg, rim, 0.26)!
        : Color.lerp(bg, Colors.black, 0.22)!;
    final lipColor = isFilled
        ? Color.lerp(rim, Colors.black, 0.18)!
        : Color.lerp(rim, Colors.black, 0.62)!;

    final lipHeight = enabled ? (_pressed ? 1.0 : (widget.compact ? 3.5 : 4.5)) : 0.0;
    final pressOffsetY = enabled && _pressed ? (widget.compact ? 2.5 : 3.5) : 0.0;

    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (widget.icon != null) ...<Widget>[
          Icon(widget.icon, size: widget.compact ? 17.5 : 20),
          SizedBox(width: widget.compact ? 6 : 8),
        ],
        Flexible(
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: isFilled ? FontWeight.w900 : FontWeight.w800,
              fontSize: widget.compact ? 13 : 14.8,
              letterSpacing: 0.15,
            ),
          ),
        ),
        if (widget.badgeText != null) ...<Widget>[
          const SizedBox(width: 7),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 1.5),
            decoration: BoxDecoration(
              color: isFilled
                  ? Colors.black.withValues(alpha: 0.18)
                  : rim.withValues(alpha: 0.24),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isFilled
                    ? Colors.white.withValues(alpha: 0.22)
                    : rim.withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              widget.badgeText!,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: isFilled ? fg : AppTheme.goldLight,
              ),
            ),
          ),
        ],
      ],
    );

    final innerButton = isFilled
        ? FilledButton(
            statesController: _states,
            onPressed: widget.onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              foregroundColor: fg,
              disabledBackgroundColor: Colors.transparent,
              disabledForegroundColor: const Color(0xFF64748B),
              elevation: 0,
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPad,
                vertical: verticalPad,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radius),
              ),
            ),
            child: content,
          )
        : OutlinedButton(
            statesController: _states,
            onPressed: widget.onPressed,
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: fg,
              disabledBackgroundColor: Colors.transparent,
              disabledForegroundColor: const Color(0xFF475569),
              side: BorderSide.none,
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPad,
                vertical: verticalPad,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radius),
              ),
            ),
            child: content,
          );

    Widget button = Transform.translate(
      offset: Offset(0, pressOffsetY),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: enabled
              ? LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[topColor, bg, bottomColor],
                )
              : const LinearGradient(
                  colors: <Color>[Color(0xFF1A273D), Color(0xFF152033)],
                ),
          border: Border.all(
            color: enabled
                ? (isFilled
                    ? Colors.white.withValues(alpha: 0.42)
                    : rim.withValues(alpha: 0.56))
                : Colors.white.withValues(alpha: 0.08),
            width: isFilled ? 1.4 : 1.5,
          ),
          boxShadow: enabled
              ? <BoxShadow>[
                  BoxShadow(
                    color: lipColor,
                    offset: Offset(0, lipHeight),
                    blurRadius: 0,
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.36),
                    offset: Offset(0, lipHeight + 3),
                    blurRadius: 10,
                  ),
                ]
              : const <BoxShadow>[],
        ),
        child: Stack(
          children: <Widget>[
            // Top chamfer highlight strip
            if (enabled)
              Positioned(
                top: 1.5,
                left: 10,
                right: 10,
                child: IgnorePointer(
                  child: Container(
                    height: 2,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      gradient: LinearGradient(
                        colors: <Color>[
                          Colors.white.withValues(alpha: 0.0),
                          Colors.white.withValues(alpha: isFilled ? 0.45 : 0.16),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            innerButton,
          ],
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      button = Tooltip(message: widget.tooltip!, child: button);
    }
    if (widget.expand) {
      return SizedBox(width: double.infinity, child: button);
    }
    return button;
  }
}

/// Wide volumetric Nintendo Switch-style card button used for Main Menu game modes.
/// Built directly on [FilledButton] / [OutlinedButton] ([ButtonStyleButton]).
class MenuModeCardButton extends StatefulWidget {
  const MenuModeCardButton({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onPressed,
    this.accentColor = AppTheme.gold,
    this.badgeText,
    this.isPrimaryHero = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback? onPressed;
  final Color accentColor;
  final String? badgeText;
  final bool isPrimaryHero;

  @override
  State<MenuModeCardButton> createState() => _MenuModeCardButtonState();
}

class _MenuModeCardButtonState extends State<MenuModeCardButton> {
  final WidgetStatesController _states = WidgetStatesController();
  bool _pressed = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _states.addListener(_onStatesChanged);
  }

  void _onStatesChanged() {
    if (!mounted) return;
    final nextPressed = _states.value.contains(WidgetState.pressed);
    final nextHovered = _states.value.contains(WidgetState.hovered);
    if (nextPressed != _pressed || nextHovered != _hovered) {
      setState(() {
        _pressed = nextPressed;
        _hovered = nextHovered;
      });
    }
  }

  @override
  void dispose() {
    _states.removeListener(_onStatesChanged);
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.accentColor;
    final hero = widget.isPrimaryHero;
    final enabled = widget.onPressed != null;

    final topFace = hero
        ? Color.lerp(accent, Colors.white, _hovered ? 0.25 : 0.16)!
        : Color.lerp(
            const Color(0xFF1A2D4C),
            Colors.white,
            _hovered ? 0.08 : 0.03,
          )!;
    final midFace = hero ? accent : const Color(0xFF14233C);
    final bottomFace = hero
        ? Color.lerp(accent, Colors.black, 0.22)!
        : const Color(0xFF0E1A2E);
    final lipColor = hero
        ? Color.lerp(accent, Colors.black, 0.45)!
        : Color.lerp(accent, Colors.black, 0.65)!;

    final lipHeight = enabled ? (_pressed ? 1.5 : 5.0) : 0.0;
    final pressOffsetY = enabled && _pressed ? 3.5 : 0.0;

    final child = Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          // Volumetric beveled 3D icon medallion
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: hero
                    ? <Color>[
                        const Color(0x33041322),
                        const Color(0x1A041322),
                      ]
                    : <Color>[
                        Color.lerp(accent, Colors.white, 0.18)!
                            .withValues(alpha: 0.30),
                        accent.withValues(alpha: 0.14),
                      ],
              ),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: hero
                    ? Colors.white.withValues(alpha: 0.32)
                    : accent.withValues(alpha: 0.58),
                width: 1.4,
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: hero
                      ? const Color(0x40041322)
                      : lipColor.withValues(alpha: 0.8),
                  offset: const Offset(0, 2.5),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Icon(
              widget.icon,
              size: 26,
              color: hero ? const Color(0xFF041322) : accent,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w900,
                          color: hero
                              ? const Color(0xFF041322)
                              : AppTheme.ivory,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                    if (widget.badgeText != null) ...<Widget>[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: hero
                              ? const Color(0x29041322)
                              : accent.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: hero
                                ? const Color(0x22041322)
                                : accent.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          widget.badgeText!,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.4,
                            color: hero
                                ? const Color(0xFF041322)
                                : accent,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  widget.subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.3,
                    height: 1.28,
                    fontWeight: FontWeight.w600,
                    color: hero
                        ? const Color(0xCC061C30)
                        : AppTheme.mutedText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: hero
                  ? const Color(0x26041322)
                  : Colors.white.withValues(alpha: 0.08),
              shape: BoxShape.circle,
              border: Border.all(
                color: hero
                    ? Colors.white.withValues(alpha: 0.28)
                    : accent.withValues(alpha: 0.32),
              ),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x33000000),
                  offset: Offset(0, 1.5),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: hero ? const Color(0xFF041322) : accent,
            ),
          ),
        ],
      ),
    );

    final innerBtn = hero
        ? FilledButton(
            statesController: _states,
            onPressed: widget.onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              foregroundColor: const Color(0xFF041322),
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            child: child,
          )
        : OutlinedButton(
            statesController: _states,
            onPressed: widget.onPressed,
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: AppTheme.ivory,
              side: BorderSide.none,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            child: child,
          );

    return Transform.translate(
      offset: Offset(0, pressOffsetY),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[topFace, midFace, bottomFace],
          ),
          border: Border.all(
            color: hero
                ? Colors.white.withValues(alpha: 0.45)
                : accent.withValues(alpha: 0.52),
            width: 1.5,
          ),
          boxShadow: enabled
              ? <BoxShadow>[
                  BoxShadow(
                    color: lipColor,
                    offset: Offset(0, lipHeight),
                    blurRadius: 0,
                  ),
                  BoxShadow(
                    color: (hero ? accent : Colors.black)
                        .withValues(alpha: hero ? 0.28 : 0.42),
                    offset: Offset(0, lipHeight + 5),
                    blurRadius: 16,
                  ),
                ]
              : const <BoxShadow>[],
        ),
        child: Stack(
          children: <Widget>[
            // Glossy top chamfer highlight rim
            Positioned(
              top: 2,
              left: 14,
              right: 14,
              child: IgnorePointer(
                child: Container(
                  height: 2.2,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    gradient: LinearGradient(
                      colors: <Color>[
                        Colors.white.withValues(alpha: 0.0),
                        Colors.white.withValues(alpha: hero ? 0.52 : 0.20),
                        Colors.white.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            innerBtn,
          ],
        ),
      ),
    );
  }
}

/// Standardized top navigation bar for sub-screens (Single Player, Multiplayer, Settings).
class SubScreenHeaderBar extends StatelessWidget {
  const SubScreenHeaderBar({
    super.key,
    required this.backLabel,
    required this.onBack,
    this.trailing,
  });

  final String backLabel;
  final VoidCallback onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        GameActionButton(
          label: backLabel,
          icon: Icons.arrow_back_rounded,
          variant: GameButtonVariant.secondary,
          compact: true,
          onPressed: onBack,
        ),
        const SizedBox(width: 10),
        if (trailing != null) Expanded(child: Align(
          alignment: Alignment.centerRight,
          child: trailing!,
        )),
      ],
    );
  }
}
