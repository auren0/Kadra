import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../icons/app_icons.dart';
import '../theme/app_theme.dart';
import '../tokens/design_tokens.dart';
import 'app_button.dart';
import 'app_surface.dart';

/// Shows an accessible modal [AppDialog] without Material or Cupertino dependencies.
///
/// Features focus trapping, Escape dismiss, barrier dismiss, smooth entrance animation,
/// and screen reader dialog semantics.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  String? barrierLabel,
}) {
  final AppThemeData theme = AppTheme.of(context);
  final FocusNode? priorFocus = FocusManager.instance.primaryFocus;

  return Navigator.of(context)
      .push<T>(
        PageRouteBuilder<T>(
          opaque: false,
          barrierDismissible: barrierDismissible,
          barrierColor: theme.colors.scrim,
          barrierLabel: barrierLabel ?? 'Dismiss dialog',
          transitionDuration: AppMotion.resolve(context, AppMotion.fast),
          reverseTransitionDuration: AppMotion.resolve(context, AppMotion.fast),
          pageBuilder:
              (
                BuildContext routeContext,
                Animation<double> animation,
                Animation<double> secondaryAnimation,
              ) {
                return AppThemeScope(
                  data: theme,
                  child: _AppDialogHost(
                    barrierDismissible: barrierDismissible,
                    child: builder(routeContext),
                  ),
                );
              },
          transitionsBuilder:
              (
                BuildContext context,
                Animation<double> animation,
                Animation<double> secondaryAnimation,
                Widget child,
              ) {
                final CurvedAnimation curved = CurvedAnimation(
                  parent: animation,
                  curve: AppMotion.emphasized,
                );
                return FadeTransition(
                  opacity: curved,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
                    child: child,
                  ),
                );
              },
        ),
      )
      .then((T? result) {
        if (priorFocus != null && priorFocus.canRequestFocus) {
          priorFocus.requestFocus();
        }
        return result;
      });
}

class _AppDialogHost extends StatelessWidget {
  const _AppDialogHost({required this.barrierDismissible, required this.child});

  final bool barrierDismissible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FocusScope(
      autofocus: true,
      child: Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.escape): _DialogDismissIntent(),
        },
        child: Actions(
          actions: <Type, Action<Intent>>{
            _DialogDismissIntent: CallbackAction<_DialogDismissIntent>(
              onInvoke: (_) {
                if (barrierDismissible) {
                  Navigator.of(context).maybePop();
                }
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (barrierDismissible) {
                Navigator.of(context).maybePop();
              }
            },
            child: Center(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {}, // Prevent taps inside dialog from closing it
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialogDismissIntent extends Intent {
  const _DialogDismissIntent();
}

/// Modal dialog window of the Kadra design system.
///
/// Designed to be presented via [showAppDialog].
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    required this.content,
    this.title,
    this.titleText,
    this.actions,
    this.showCloseButton = true,
    this.onClose,
    this.maxWidth = 520.0,
    this.padding,
  }) : assert(
         title == null || titleText == null,
         'Cannot specify both title and titleText',
       );

  /// Main content body of the dialog.
  final Widget content;

  /// Custom title widget.
  final Widget? title;

  /// Plain string title.
  final String? titleText;

  /// Optional actions list (typically [AppButton]s).
  final List<Widget>? actions;

  /// Whether to render a close 'X' icon button in the top right.
  final bool showCloseButton;

  /// Callback when close button is pressed. Defaults to `Navigator.of(context).maybePop()`.
  final VoidCallback? onClose;

  /// Maximum horizontal width in logical pixels.
  final double maxWidth;

  /// Custom padding for the dialog surface.
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final Size screenSize = MediaQuery.sizeOf(context);
    final double horizontalPadding = (screenSize.width < 400) ? 16.0 : 32.0;
    final double effectiveMaxWidth =
        (screenSize.width - (horizontalPadding * 2)).clamp(280.0, maxWidth);

    final Widget? effectiveTitle =
        title ??
        (titleText != null
            ? Text(
                titleText!,
                style: theme.typography.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              )
            : null);

    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: titleText ?? 'Dialog',
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: effectiveMaxWidth,
          minWidth: 280.0,
          maxHeight: screenSize.height - 48.0,
        ),
        child: AppSurface(
          level: AppSurfaceLevel.raised,
          elevation: 4,
          radius: AppRadii.xl,
          padding: padding ?? const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (effectiveTitle != null || showCloseButton) ...<Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    if (effectiveTitle != null)
                      Expanded(child: effectiveTitle)
                    else
                      const Spacer(),
                    if (showCloseButton)
                      AppIconButton(
                        icon: AppIcons.close,
                        semanticLabel: 'Close dialog',
                        onPressed:
                            onClose ?? () => Navigator.of(context).maybePop(),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              Flexible(child: SingleChildScrollView(child: content)),
              if (actions != null && actions!.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.lg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    for (int i = 0; i < actions!.length; i++) ...<Widget>[
                      if (i > 0) const SizedBox(width: AppSpacing.sm),
                      actions![i],
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
