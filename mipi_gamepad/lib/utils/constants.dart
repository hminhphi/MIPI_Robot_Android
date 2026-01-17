import 'package:flutter/material.dart';

class AppDimens {
  static const double controlContainerBorderRadius = 71;
  static const Offset controlHighlightOffset = Offset(-1, -4);
  static const double controlHighlightBlurRadius = 4.5;
  static const double controlHighlightSpreadRadius = -2;
  static const Offset controlShadowOffset = Offset(1, 4);
  static const double controlShadowBlurRadius = 8;
  static const double controlShadowSpreadRadius = 1;

  static const Offset joystickHighlightOffset = Offset(-2, -5);
  static const double joystickHighlightBlurRadius = 10;
  static const double joystickHighlightSpreadRadius = 2;
  static const Offset joystickShadowOffset = Offset(2, 8);
  static const double joystickShadowBlurRadius = 10;
  static const double joystickShadowSpreadRadius = 2;

  static const double controlThumbBorderRadius = 15;
  static const double controlThumbShadowBlurRadius = 8;
  static const double controlThumbShadowSpreadRadius = 2;

  static const double glowButtonBorderRadius = 25;
  static const double glowButtonBorderWidth = 2;
  static const double glowButtonShadowBlurRadius = 15;
  static const double glowButtonShadowSpreadRadius = 2;

  static const double neumorphicBorderRadius = 16;
  static const Offset neumorphicShadowOffset = Offset(4, 4);
  static const Offset neumorphicHighlightOffset = Offset(-4, -4);
  static const double neumorphicShadowBlurRadius = 15;
  static const double neumorphicShadowSpreadRadius = 1;

  static const double glassDefaultOpacity = 0.3;
  static const double glassBorderWidth = 1;
  static const double glassBorderRadius = 16;
}

class AppColors {
  static const Color background = Color(0xFF121212);
  static const Color surface = Color(0xFF1E1E1E);
  static const Color accent = Color.fromARGB(255, 255, 107, 1);
  static const Color textPrimary = Colors.white;
  static const Color textSecondary = Colors.white70;
  
  static const Color shadowLight = Color(0xFF2C2C2C);
  static const Color shadowDark = Color(0xFF000000);

  // Control surface colors
  static const Color controlSurface = Color(0xFF6C6B6B);
  static const Color controlHighlight = Color.fromARGB(64, 255, 255, 255);
  static const Color controlShadow = Color.fromARGB(64, 0, 0, 0);
}

class AppStyles {
  /// Common style for control containers (throttle track, joystick base, buttons)
  static BoxDecoration controlContainerDecoration({
    double borderRadius = AppDimens.controlContainerBorderRadius,
    Color? color,
  }) {
    return BoxDecoration(
      color: color ?? AppColors.controlSurface,
      borderRadius: BorderRadius.circular(borderRadius),
      boxShadow: const [
        BoxShadow(
          color: AppColors.controlHighlight,
          offset: AppDimens.controlHighlightOffset,
          blurRadius: AppDimens.controlHighlightBlurRadius,
          spreadRadius: AppDimens.controlHighlightSpreadRadius,
        ),
        BoxShadow(
          color: AppColors.controlShadow,
          offset: AppDimens.controlShadowOffset,
          blurRadius: AppDimens.controlShadowBlurRadius,
          spreadRadius: AppDimens.controlShadowSpreadRadius,
        ),
      ],
    );
  }

  /// Style for joystick base with stronger shadows
  static BoxDecoration joystickBaseDecoration({
    double borderRadius = AppDimens.controlContainerBorderRadius,
  }) {
    return BoxDecoration(
      color: AppColors.controlSurface,
      borderRadius: BorderRadius.circular(borderRadius),
      boxShadow: const [
        BoxShadow(
          color: AppColors.controlHighlight,
          offset: AppDimens.joystickHighlightOffset,
          blurRadius: AppDimens.joystickHighlightBlurRadius,
          spreadRadius: AppDimens.joystickHighlightSpreadRadius,
        ),
        BoxShadow(
          color: Color.fromARGB(125, 0, 0, 0),
          offset: AppDimens.joystickShadowOffset,
          blurRadius: AppDimens.joystickShadowBlurRadius,
          spreadRadius: AppDimens.joystickShadowSpreadRadius,
        ),
      ],
    );
  }

  /// Style for control thumb/handle (throttle handle)
  static BoxDecoration controlThumbDecoration({
    Color color = AppColors.accent,
    double borderRadius = AppDimens.controlThumbBorderRadius,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(borderRadius),
      boxShadow: [
        BoxShadow(
          color: color.withValues(alpha: 0.4),
          blurRadius: AppDimens.controlThumbShadowBlurRadius,
          spreadRadius: AppDimens.controlThumbShadowSpreadRadius,
        ),
      ],
    );
  }

  /// Style for buttons with glow effect
  static BoxDecoration glowButtonDecoration({
    required Color glowColor,
    double borderRadius = AppDimens.glowButtonBorderRadius,
    bool active = true,
  }) {
    return BoxDecoration(
      color: AppColors.controlSurface,
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(color: glowColor, width: AppDimens.glowButtonBorderWidth),
      boxShadow: active
          ? [
              BoxShadow(
                color: glowColor.withValues(alpha: 0.3),
                blurRadius: AppDimens.glowButtonShadowBlurRadius,
                spreadRadius: AppDimens.glowButtonShadowSpreadRadius,
              ),
            ]
          : null,
    );
  }

  static BoxDecoration neumorphicDecoration({
    Color color = AppColors.surface,
    double borderRadius = AppDimens.neumorphicBorderRadius,
    bool pressed = false,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(borderRadius),
      boxShadow: pressed
          ? [
              // Inner shadow simulation for pressed state
              BoxShadow(
                color: AppColors.shadowDark.withValues(alpha: 0.5),
                offset: AppDimens.neumorphicShadowOffset,
                blurRadius: AppDimens.neumorphicShadowBlurRadius,
                spreadRadius: AppDimens.neumorphicShadowSpreadRadius,
              ),
              BoxShadow(
                color: AppColors.shadowLight.withValues(alpha: 0.1),
                offset: AppDimens.neumorphicHighlightOffset,
                blurRadius: AppDimens.neumorphicShadowBlurRadius,
                spreadRadius: AppDimens.neumorphicShadowSpreadRadius,
              ),
            ]
          : [
              BoxShadow(
                color: AppColors.shadowDark,
                offset: AppDimens.neumorphicShadowOffset,
                blurRadius: AppDimens.neumorphicShadowBlurRadius,
                spreadRadius: AppDimens.neumorphicShadowSpreadRadius,
              ),
              BoxShadow(
                color: AppColors.shadowLight,
                offset: AppDimens.neumorphicHighlightOffset,
                blurRadius: AppDimens.neumorphicShadowBlurRadius,
                spreadRadius: AppDimens.neumorphicShadowSpreadRadius,
              ),
            ],
    );
  }
  
  static BoxDecoration glassDecoration({
    Color color = Colors.black,
    double opacity = AppDimens.glassDefaultOpacity,
    double borderRadius = AppDimens.glassBorderRadius,
  }) {
    return BoxDecoration(
      color: color.withValues(alpha: opacity),
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.1),
        width: AppDimens.glassBorderWidth,
      ),
    );
  }
}
