// The ONLY file in the code base that may reference `FluentIcons` directly.
// Everything else uses the semantic catalogue [AppIcons] + the [AppIcon] widget.
import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/widgets.dart';

/// A semantic icon with Regular and Filled variants at two design sizes.
///
/// Fluent icons are drawn for specific pixel grids; we keep the 20 px and
/// 24 px masters and choose the closest one for the requested size.
@immutable
final class AppIconGlyph {
  const AppIconGlyph({
    required this.name,
    required this.regular20,
    required this.filled20,
    required this.regular24,
    required this.filled24,
  });

  /// Stable semantic name (used by tests, icon gallery, command registry).
  final String name;
  final IconData regular20;
  final IconData filled20;
  final IconData regular24;
  final IconData filled24;

  /// Sizes up to this value use the 20 px master, larger use 24 px.
  static const double smallMasterMaxSize = 22;

  IconData resolve({required double size, bool filled = false}) {
    final bool small = size <= smallMasterMaxSize;
    if (filled) return small ? filled20 : filled24;
    return small ? regular20 : regular24;
  }

  @override
  String toString() => 'AppIconGlyph($name)';
}

/// Semantic icon catalogue backed by Microsoft Fluent UI System Icons (MIT).
///
/// Adding an icon: verify the identifier exists in the pinned
/// `fluentui_system_icons` version for all four variants, then add a constant
/// here and to [all]. Never invent identifiers.
abstract final class AppIcons {
  // General actions
  static const AppIconGlyph add = AppIconGlyph(
    name: 'add',
    regular20: FluentIcons.add_20_regular,
    filled20: FluentIcons.add_20_filled,
    regular24: FluentIcons.add_24_regular,
    filled24: FluentIcons.add_24_filled,
  );
  static const AppIconGlyph close = AppIconGlyph(
    name: 'close',
    regular20: FluentIcons.dismiss_20_regular,
    filled20: FluentIcons.dismiss_20_filled,
    regular24: FluentIcons.dismiss_24_regular,
    filled24: FluentIcons.dismiss_24_filled,
  );
  static const AppIconGlyph more = AppIconGlyph(
    name: 'more',
    regular20: FluentIcons.more_horizontal_20_regular,
    filled20: FluentIcons.more_horizontal_20_filled,
    regular24: FluentIcons.more_horizontal_24_regular,
    filled24: FluentIcons.more_horizontal_24_filled,
  );
  static const AppIconGlyph menu = AppIconGlyph(
    name: 'menu',
    regular20: FluentIcons.navigation_20_regular,
    filled20: FluentIcons.navigation_20_filled,
    regular24: FluentIcons.navigation_24_regular,
    filled24: FluentIcons.navigation_24_filled,
  );
  static const AppIconGlyph search = AppIconGlyph(
    name: 'search',
    regular20: FluentIcons.search_20_regular,
    filled20: FluentIcons.search_20_filled,
    regular24: FluentIcons.search_24_regular,
    filled24: FluentIcons.search_24_filled,
  );
  static const AppIconGlyph settings = AppIconGlyph(
    name: 'settings',
    regular20: FluentIcons.settings_20_regular,
    filled20: FluentIcons.settings_20_filled,
    regular24: FluentIcons.settings_24_regular,
    filled24: FluentIcons.settings_24_filled,
  );
  static const AppIconGlyph home = AppIconGlyph(
    name: 'home',
    regular20: FluentIcons.home_20_regular,
    filled20: FluentIcons.home_20_filled,
    regular24: FluentIcons.home_24_regular,
    filled24: FluentIcons.home_24_filled,
  );
  static const AppIconGlyph folder = AppIconGlyph(
    name: 'folder',
    regular20: FluentIcons.folder_20_regular,
    filled20: FluentIcons.folder_20_filled,
    regular24: FluentIcons.folder_24_regular,
    filled24: FluentIcons.folder_24_filled,
  );
  static const AppIconGlyph folderOpen = AppIconGlyph(
    name: 'folderOpen',
    regular20: FluentIcons.folder_open_20_regular,
    filled20: FluentIcons.folder_open_20_filled,
    regular24: FluentIcons.folder_open_24_regular,
    filled24: FluentIcons.folder_open_24_filled,
  );

  // Editing
  static const AppIconGlyph undo = AppIconGlyph(
    name: 'undo',
    regular20: FluentIcons.arrow_undo_20_regular,
    filled20: FluentIcons.arrow_undo_20_filled,
    regular24: FluentIcons.arrow_undo_24_regular,
    filled24: FluentIcons.arrow_undo_24_filled,
  );
  static const AppIconGlyph redo = AppIconGlyph(
    name: 'redo',
    regular20: FluentIcons.arrow_redo_20_regular,
    filled20: FluentIcons.arrow_redo_20_filled,
    regular24: FluentIcons.arrow_redo_24_regular,
    filled24: FluentIcons.arrow_redo_24_filled,
  );
  static const AppIconGlyph copy = AppIconGlyph(
    name: 'copy',
    regular20: FluentIcons.copy_20_regular,
    filled20: FluentIcons.copy_20_filled,
    regular24: FluentIcons.copy_24_regular,
    filled24: FluentIcons.copy_24_filled,
  );
  static const AppIconGlyph cut = AppIconGlyph(
    name: 'cut',
    regular20: FluentIcons.cut_20_regular,
    filled20: FluentIcons.cut_20_filled,
    regular24: FluentIcons.cut_24_regular,
    filled24: FluentIcons.cut_24_filled,
  );
  static const AppIconGlyph delete = AppIconGlyph(
    name: 'delete',
    regular20: FluentIcons.delete_20_regular,
    filled20: FluentIcons.delete_20_filled,
    regular24: FluentIcons.delete_24_regular,
    filled24: FluentIcons.delete_24_filled,
  );
  static const AppIconGlyph save = AppIconGlyph(
    name: 'save',
    regular20: FluentIcons.save_20_regular,
    filled20: FluentIcons.save_20_filled,
    regular24: FluentIcons.save_24_regular,
    filled24: FluentIcons.save_24_filled,
  );
  static const AppIconGlyph export = AppIconGlyph(
    name: 'export',
    regular20: FluentIcons.arrow_export_ltr_20_regular,
    filled20: FluentIcons.arrow_export_ltr_20_filled,
    regular24: FluentIcons.arrow_export_ltr_24_regular,
    filled24: FluentIcons.arrow_export_ltr_24_filled,
  );
  static const AppIconGlyph import = AppIconGlyph(
    name: 'import',
    regular20: FluentIcons.arrow_import_20_regular,
    filled20: FluentIcons.arrow_import_20_filled,
    regular24: FluentIcons.arrow_import_24_regular,
    filled24: FluentIcons.arrow_import_24_filled,
  );
  static const AppIconGlyph zoomIn = AppIconGlyph(
    name: 'zoomIn',
    regular20: FluentIcons.zoom_in_20_regular,
    filled20: FluentIcons.zoom_in_20_filled,
    regular24: FluentIcons.zoom_in_24_regular,
    filled24: FluentIcons.zoom_in_24_filled,
  );
  static const AppIconGlyph zoomOut = AppIconGlyph(
    name: 'zoomOut',
    regular20: FluentIcons.zoom_out_20_regular,
    filled20: FluentIcons.zoom_out_20_filled,
    regular24: FluentIcons.zoom_out_24_regular,
    filled24: FluentIcons.zoom_out_24_filled,
  );

  // Content types / tools
  static const AppIconGlyph design = AppIconGlyph(
    name: 'design',
    regular20: FluentIcons.design_ideas_20_regular,
    filled20: FluentIcons.design_ideas_20_filled,
    regular24: FluentIcons.design_ideas_24_regular,
    filled24: FluentIcons.design_ideas_24_filled,
  );
  static const AppIconGlyph videoClip = AppIconGlyph(
    name: 'videoClip',
    regular20: FluentIcons.video_clip_20_regular,
    filled20: FluentIcons.video_clip_20_filled,
    regular24: FluentIcons.video_clip_24_regular,
    filled24: FluentIcons.video_clip_24_filled,
  );
  static const AppIconGlyph image = AppIconGlyph(
    name: 'image',
    regular20: FluentIcons.image_20_regular,
    filled20: FluentIcons.image_20_filled,
    regular24: FluentIcons.image_24_regular,
    filled24: FluentIcons.image_24_filled,
  );
  static const AppIconGlyph text = AppIconGlyph(
    name: 'text',
    regular20: FluentIcons.text_t_20_regular,
    filled20: FluentIcons.text_t_20_filled,
    regular24: FluentIcons.text_t_24_regular,
    filled24: FluentIcons.text_t_24_filled,
  );
  static const AppIconGlyph shapes = AppIconGlyph(
    name: 'shapes',
    regular20: FluentIcons.shapes_20_regular,
    filled20: FluentIcons.shapes_20_filled,
    regular24: FluentIcons.shapes_24_regular,
    filled24: FluentIcons.shapes_24_filled,
  );
  static const AppIconGlyph layers = AppIconGlyph(
    name: 'layers',
    regular20: FluentIcons.layer_20_regular,
    filled20: FluentIcons.layer_20_filled,
    regular24: FluentIcons.layer_24_regular,
    filled24: FluentIcons.layer_24_filled,
  );
  static const AppIconGlyph music = AppIconGlyph(
    name: 'music',
    regular20: FluentIcons.music_note_2_20_regular,
    filled20: FluentIcons.music_note_2_20_filled,
    regular24: FluentIcons.music_note_2_24_regular,
    filled24: FluentIcons.music_note_2_24_filled,
  );
  static const AppIconGlyph sticker = AppIconGlyph(
    name: 'sticker',
    regular20: FluentIcons.sticker_20_regular,
    filled20: FluentIcons.sticker_20_filled,
    regular24: FluentIcons.sticker_24_regular,
    filled24: FluentIcons.sticker_24_filled,
  );
  static const AppIconGlyph crop = AppIconGlyph(
    name: 'crop',
    regular20: FluentIcons.crop_20_regular,
    filled20: FluentIcons.crop_20_filled,
    regular24: FluentIcons.crop_24_regular,
    filled24: FluentIcons.crop_24_filled,
  );
  static const AppIconGlyph filter = AppIconGlyph(
    name: 'filter',
    regular20: FluentIcons.filter_20_regular,
    filled20: FluentIcons.filter_20_filled,
    regular24: FluentIcons.filter_24_regular,
    filled24: FluentIcons.filter_24_filled,
  );
  static const AppIconGlyph splitClip = AppIconGlyph(
    name: 'splitClip',
    regular20: FluentIcons.split_vertical_20_regular,
    filled20: FluentIcons.split_vertical_20_filled,
    regular24: FluentIcons.split_vertical_24_regular,
    filled24: FluentIcons.split_vertical_24_filled,
  );
  static const AppIconGlyph ai = AppIconGlyph(
    name: 'ai',
    regular20: FluentIcons.sparkle_20_regular,
    filled20: FluentIcons.sparkle_20_filled,
    regular24: FluentIcons.sparkle_24_regular,
    filled24: FluentIcons.sparkle_24_filled,
  );

  // Playback
  static const AppIconGlyph play = AppIconGlyph(
    name: 'play',
    regular20: FluentIcons.play_20_regular,
    filled20: FluentIcons.play_20_filled,
    regular24: FluentIcons.play_24_regular,
    filled24: FluentIcons.play_24_filled,
  );
  static const AppIconGlyph pause = AppIconGlyph(
    name: 'pause',
    regular20: FluentIcons.pause_20_regular,
    filled20: FluentIcons.pause_20_filled,
    regular24: FluentIcons.pause_24_regular,
    filled24: FluentIcons.pause_24_filled,
  );
  static const AppIconGlyph volume = AppIconGlyph(
    name: 'volume',
    regular20: FluentIcons.speaker_2_20_regular,
    filled20: FluentIcons.speaker_2_20_filled,
    regular24: FluentIcons.speaker_2_24_regular,
    filled24: FluentIcons.speaker_2_24_filled,
  );

  // State / visibility
  static const AppIconGlyph visible = AppIconGlyph(
    name: 'visible',
    regular20: FluentIcons.eye_20_regular,
    filled20: FluentIcons.eye_20_filled,
    regular24: FluentIcons.eye_24_regular,
    filled24: FluentIcons.eye_24_filled,
  );
  static const AppIconGlyph hidden = AppIconGlyph(
    name: 'hidden',
    regular20: FluentIcons.eye_off_20_regular,
    filled20: FluentIcons.eye_off_20_filled,
    regular24: FluentIcons.eye_off_24_regular,
    filled24: FluentIcons.eye_off_24_filled,
  );
  static const AppIconGlyph locked = AppIconGlyph(
    name: 'locked',
    regular20: FluentIcons.lock_closed_20_regular,
    filled20: FluentIcons.lock_closed_20_filled,
    regular24: FluentIcons.lock_closed_24_regular,
    filled24: FluentIcons.lock_closed_24_filled,
  );
  static const AppIconGlyph unlocked = AppIconGlyph(
    name: 'unlocked',
    regular20: FluentIcons.lock_open_20_regular,
    filled20: FluentIcons.lock_open_20_filled,
    regular24: FluentIcons.lock_open_24_regular,
    filled24: FluentIcons.lock_open_24_filled,
  );
  static const AppIconGlyph themeDark = AppIconGlyph(
    name: 'themeDark',
    regular20: FluentIcons.weather_moon_20_regular,
    filled20: FluentIcons.weather_moon_20_filled,
    regular24: FluentIcons.weather_moon_24_regular,
    filled24: FluentIcons.weather_moon_24_filled,
  );
  static const AppIconGlyph themeLight = AppIconGlyph(
    name: 'themeLight',
    regular20: FluentIcons.weather_sunny_20_regular,
    filled20: FluentIcons.weather_sunny_20_filled,
    regular24: FluentIcons.weather_sunny_24_regular,
    filled24: FluentIcons.weather_sunny_24_filled,
  );
  static const AppIconGlyph info = AppIconGlyph(
    name: 'info',
    regular20: FluentIcons.info_20_regular,
    filled20: FluentIcons.info_20_filled,
    regular24: FluentIcons.info_24_regular,
    filled24: FluentIcons.info_24_filled,
  );
  static const AppIconGlyph warning = AppIconGlyph(
    name: 'warning',
    regular20: FluentIcons.warning_20_regular,
    filled20: FluentIcons.warning_20_filled,
    regular24: FluentIcons.warning_24_regular,
    filled24: FluentIcons.warning_24_filled,
  );
  static const AppIconGlyph error = AppIconGlyph(
    name: 'error',
    regular20: FluentIcons.error_circle_20_regular,
    filled20: FluentIcons.error_circle_20_filled,
    regular24: FluentIcons.error_circle_24_regular,
    filled24: FluentIcons.error_circle_24_filled,
  );
  static const AppIconGlyph checkmark = AppIconGlyph(
    name: 'checkmark',
    regular20: FluentIcons.checkmark_20_regular,
    filled20: FluentIcons.checkmark_20_filled,
    regular24: FluentIcons.checkmark_24_regular,
    filled24: FluentIcons.checkmark_24_filled,
  );
  static const AppIconGlyph keyboard = AppIconGlyph(
    name: 'keyboard',
    regular20: FluentIcons.keyboard_20_regular,
    filled20: FluentIcons.keyboard_20_filled,
    regular24: FluentIcons.keyboard_24_regular,
    filled24: FluentIcons.keyboard_24_filled,
  );
  static const AppIconGlyph chevronLeft = AppIconGlyph(
    name: 'chevronLeft',
    regular20: FluentIcons.chevron_left_20_regular,
    filled20: FluentIcons.chevron_left_20_filled,
    regular24: FluentIcons.chevron_left_24_regular,
    filled24: FluentIcons.chevron_left_24_filled,
  );
  static const AppIconGlyph chevronRight = AppIconGlyph(
    name: 'chevronRight',
    regular20: FluentIcons.chevron_right_20_regular,
    filled20: FluentIcons.chevron_right_20_filled,
    regular24: FluentIcons.chevron_right_24_regular,
    filled24: FluentIcons.chevron_right_24_filled,
  );
  static const AppIconGlyph chevronDown = AppIconGlyph(
    name: 'chevronDown',
    regular20: FluentIcons.chevron_down_20_regular,
    filled20: FluentIcons.chevron_down_20_filled,
    regular24: FluentIcons.chevron_down_24_regular,
    filled24: FluentIcons.chevron_down_24_filled,
  );
  static const AppIconGlyph chevronUp = AppIconGlyph(
    name: 'chevronUp',
    regular20: FluentIcons.chevron_up_20_regular,
    filled20: FluentIcons.chevron_up_20_filled,
    regular24: FluentIcons.chevron_up_24_regular,
    filled24: FluentIcons.chevron_up_24_filled,
  );

  // Alignment
  static const AppIconGlyph alignLeft = AppIconGlyph(
    name: 'alignLeft',
    regular20: FluentIcons.align_left_20_regular,
    filled20: FluentIcons.align_left_20_filled,
    regular24: FluentIcons.align_left_24_regular,
    filled24: FluentIcons.align_left_24_filled,
  );
  static const AppIconGlyph alignCenterHorizontal = AppIconGlyph(
    name: 'alignCenterHorizontal',
    regular20: FluentIcons.align_center_horizontal_20_regular,
    filled20: FluentIcons.align_center_horizontal_20_filled,
    regular24: FluentIcons.align_center_horizontal_24_regular,
    filled24: FluentIcons.align_center_horizontal_24_filled,
  );
  static const AppIconGlyph alignRight = AppIconGlyph(
    name: 'alignRight',
    regular20: FluentIcons.align_right_20_regular,
    filled20: FluentIcons.align_right_20_filled,
    regular24: FluentIcons.align_right_24_regular,
    filled24: FluentIcons.align_right_24_filled,
  );
  static const AppIconGlyph alignTop = AppIconGlyph(
    name: 'alignTop',
    regular20: FluentIcons.align_top_20_regular,
    filled20: FluentIcons.align_top_20_filled,
    regular24: FluentIcons.align_top_24_regular,
    filled24: FluentIcons.align_top_24_filled,
  );
  static const AppIconGlyph alignCenterVertical = AppIconGlyph(
    name: 'alignCenterVertical',
    regular20: FluentIcons.align_center_vertical_20_regular,
    filled20: FluentIcons.align_center_vertical_20_filled,
    regular24: FluentIcons.align_center_vertical_24_regular,
    filled24: FluentIcons.align_center_vertical_24_filled,
  );
  static const AppIconGlyph alignBottom = AppIconGlyph(
    name: 'alignBottom',
    regular20: FluentIcons.align_bottom_20_regular,
    filled20: FluentIcons.align_bottom_20_filled,
    regular24: FluentIcons.align_bottom_24_regular,
    filled24: FluentIcons.align_bottom_24_filled,
  );
  static const AppIconGlyph textAlignLeft = AppIconGlyph(
    name: 'textAlignLeft',
    regular20: FluentIcons.text_align_left_20_regular,
    filled20: FluentIcons.text_align_left_20_filled,
    regular24: FluentIcons.text_align_left_24_regular,
    filled24: FluentIcons.text_align_left_24_filled,
  );
  static const AppIconGlyph textAlignCenter = AppIconGlyph(
    name: 'textAlignCenter',
    regular20: FluentIcons.text_align_center_20_regular,
    filled20: FluentIcons.text_align_center_20_filled,
    regular24: FluentIcons.text_align_center_24_regular,
    filled24: FluentIcons.text_align_center_24_filled,
  );
  static const AppIconGlyph textAlignRight = AppIconGlyph(
    name: 'textAlignRight',
    regular20: FluentIcons.text_align_right_20_regular,
    filled20: FluentIcons.text_align_right_20_filled,
    regular24: FluentIcons.text_align_right_24_regular,
    filled24: FluentIcons.text_align_right_24_filled,
  );
  static const AppIconGlyph textAlignJustify = AppIconGlyph(
    name: 'textAlignJustify',
    regular20: FluentIcons.text_align_justify_20_regular,
    filled20: FluentIcons.text_align_justify_20_filled,
    regular24: FluentIcons.text_align_justify_24_regular,
    filled24: FluentIcons.text_align_justify_24_filled,
  );

  /// Every glyph, for the icon gallery and catalogue tests.
  static const List<AppIconGlyph> all = <AppIconGlyph>[
    add, close, more, menu, search, settings, home, folder, folderOpen, //
    undo, redo, copy, cut, delete, save, export, import, zoomIn, zoomOut, //
    design, videoClip, image, text, shapes, layers, music, sticker, crop, //
    filter, splitClip, ai, play, pause, volume, visible, hidden, locked, //
    unlocked, themeDark, themeLight, info, warning, error, checkmark, //
    keyboard, chevronLeft, chevronRight, chevronDown, chevronUp, //
    alignLeft,
    alignCenterHorizontal,
    alignRight,
    alignTop,
    alignCenterVertical,
    alignBottom, //
    textAlignLeft, textAlignCenter, textAlignRight, textAlignJustify,
  ];
}
