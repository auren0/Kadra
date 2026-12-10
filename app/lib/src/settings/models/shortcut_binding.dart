import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Serializable representation of a keyboard shortcut binding.
@immutable
class ShortcutBinding {
  const ShortcutBinding({
    required this.keyId,
    required this.keyLabel,
    this.control = false,
    this.meta = false,
    this.shift = false,
    this.alt = false,
  });

  /// The unique logical key identifier from Flutter's [LogicalKeyboardKey.keyId].
  final int keyId;

  /// Human-readable label for the key (e.g. 'Z', 'N', 'F1', 'Space').
  final String keyLabel;

  final bool control;
  final bool meta;
  final bool shift;
  final bool alt;

  /// Converts to Flutter's [SingleActivator].
  SingleActivator toSingleActivator() {
    return SingleActivator(
      LogicalKeyboardKey(keyId),
      control: control,
      meta: meta,
      shift: shift,
      alt: alt,
    );
  }

  /// Creates a [ShortcutBinding] from Flutter's [SingleActivator].
  factory ShortcutBinding.fromSingleActivator(SingleActivator activator) {
    return ShortcutBinding(
      keyId: activator.trigger.keyId,
      keyLabel: _deriveKeyLabel(activator.trigger),
      control: activator.control,
      meta: activator.meta,
      shift: activator.shift,
      alt: activator.alt,
    );
  }

  /// Formats this shortcut for display according to the host platform.
  ///
  /// On macOS / iOS: uses glyphs like ⌘, ⇧, ⌥, ⌃.
  /// On Linux / Windows: uses text prefixes like Ctrl+, Alt+, Shift+.
  String format(TargetPlatform platform) {
    final bool apple =
        platform == TargetPlatform.macOS || platform == TargetPlatform.iOS;

    if (apple) {
      final StringBuffer buf = StringBuffer();
      if (control) buf.write('⌃');
      if (alt) buf.write('⌥');
      if (shift) buf.write('⇧');
      if (meta) buf.write('⌘');
      buf.write(keyLabel.toUpperCase());
      return buf.toString();
    } else {
      final List<String> parts = <String>[];
      if (control) parts.add('Ctrl');
      if (alt) parts.add('Alt');
      if (shift) parts.add('Shift');
      if (meta) parts.add('Meta');
      parts.add(keyLabel.toUpperCase());
      return parts.join('+');
    }
  }

  /// Checks if this binding has an identical key trigger and modifier set as [other].
  bool matches(ShortcutBinding other) {
    return keyId == other.keyId &&
        control == other.control &&
        meta == other.meta &&
        shift == other.shift &&
        alt == other.alt;
  }

  /// Checks if this shortcut is dangerously bare (e.g. bare alphanumeric or navigation keys)
  /// which would interfere with typing in text fields or basic UI focus navigation.
  bool get isDangerousWithoutModifier {
    final bool hasModifier = control || meta || alt;
    if (hasModifier) {
      return false;
    }

    // Function keys (F1-F12) are allowed without modifiers
    if (keyId >= LogicalKeyboardKey.f1.keyId &&
        keyId <= LogicalKeyboardKey.f12.keyId) {
      return false;
    }

    // All alphanumeric, punctuation, Tab, Enter, Space, Escape, Backspace without modifiers are blocked
    return true;
  }

  /// Serializes to JSON.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'keyId': keyId,
    'keyLabel': keyLabel,
    'control': control,
    'meta': meta,
    'shift': shift,
    'alt': alt,
  };

  /// Deserializes from JSON.
  factory ShortcutBinding.fromJson(Map<String, dynamic> json) {
    return ShortcutBinding(
      keyId: json['keyId'] as int,
      keyLabel: json['keyLabel'] as String? ?? 'Key',
      control: json['control'] as bool? ?? false,
      meta: json['meta'] as bool? ?? false,
      shift: json['shift'] as bool? ?? false,
      alt: json['alt'] as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ShortcutBinding &&
          runtimeType == other.runtimeType &&
          matches(other);

  @override
  int get hashCode => Object.hash(keyId, control, meta, shift, alt);

  @override
  String toString() => format(TargetPlatform.linux);

  static String _deriveKeyLabel(LogicalKeyboardKey key) {
    if (key.keyLabel.isNotEmpty) {
      return key.keyLabel;
    }
    return key.debugName ?? 'Key';
  }
}
