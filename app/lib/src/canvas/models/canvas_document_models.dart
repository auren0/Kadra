import 'package:flutter/widgets.dart';

/// Supported layer compositing blend modes.
enum BlendModeEnum {
  normal,
  multiply,
  screen,
  overlay,
  darken,
  lighten,
  colorDodge,
  colorBurn,
  hardLight,
  softLight,
  difference,
  exclusion;

  /// String value matching Kadra's Rust schema.
  String get schemaValue {
    switch (this) {
      case BlendModeEnum.normal:
        return 'normal';
      case BlendModeEnum.multiply:
        return 'multiply';
      case BlendModeEnum.screen:
        return 'screen';
      case BlendModeEnum.overlay:
        return 'overlay';
      case BlendModeEnum.darken:
        return 'darken';
      case BlendModeEnum.lighten:
        return 'lighten';
      case BlendModeEnum.colorDodge:
        return 'color_dodge';
      case BlendModeEnum.colorBurn:
        return 'color_burn';
      case BlendModeEnum.hardLight:
        return 'hard_light';
      case BlendModeEnum.softLight:
        return 'soft_light';
      case BlendModeEnum.difference:
        return 'difference';
      case BlendModeEnum.exclusion:
        return 'exclusion';
    }
  }

  /// Human-readable label for UI controls.
  String get displayName {
    switch (this) {
      case BlendModeEnum.normal:
        return 'Normal';
      case BlendModeEnum.multiply:
        return 'Multiply';
      case BlendModeEnum.screen:
        return 'Screen';
      case BlendModeEnum.overlay:
        return 'Overlay';
      case BlendModeEnum.darken:
        return 'Darken';
      case BlendModeEnum.lighten:
        return 'Lighten';
      case BlendModeEnum.colorDodge:
        return 'Color Dodge';
      case BlendModeEnum.colorBurn:
        return 'Color Burn';
      case BlendModeEnum.hardLight:
        return 'Hard Light';
      case BlendModeEnum.softLight:
        return 'Soft Light';
      case BlendModeEnum.difference:
        return 'Difference';
      case BlendModeEnum.exclusion:
        return 'Exclusion';
    }
  }

  static BlendModeEnum fromString(String? value) {
    switch (value) {
      case 'multiply':
        return BlendModeEnum.multiply;
      case 'screen':
        return BlendModeEnum.screen;
      case 'overlay':
        return BlendModeEnum.overlay;
      case 'darken':
        return BlendModeEnum.darken;
      case 'lighten':
        return BlendModeEnum.lighten;
      case 'color_dodge':
        return BlendModeEnum.colorDodge;
      case 'color_burn':
        return BlendModeEnum.colorBurn;
      case 'hard_light':
        return BlendModeEnum.hardLight;
      case 'soft_light':
        return BlendModeEnum.softLight;
      case 'difference':
        return BlendModeEnum.difference;
      case 'exclusion':
        return BlendModeEnum.exclusion;
      case 'normal':
      default:
        return BlendModeEnum.normal;
    }
  }
}

/// Text alignment options.
enum TextAlignmentEnum {
  left,
  center,
  right,
  justify;

  String get schemaValue {
    switch (this) {
      case TextAlignmentEnum.left:
        return 'left';
      case TextAlignmentEnum.center:
        return 'center';
      case TextAlignmentEnum.right:
        return 'right';
      case TextAlignmentEnum.justify:
        return 'justify';
    }
  }

  static TextAlignmentEnum fromString(String? value) {
    switch (value) {
      case 'center':
        return TextAlignmentEnum.center;
      case 'right':
        return TextAlignmentEnum.right;
      case 'justify':
        return TextAlignmentEnum.justify;
      case 'left':
      default:
        return TextAlignmentEnum.left;
    }
  }
}

/// Media fitting options for image and video nodes.
enum MediaFitEnum {
  contain,
  cover,
  fill,
  none;

  String get schemaValue {
    switch (this) {
      case MediaFitEnum.contain:
        return 'contain';
      case MediaFitEnum.cover:
        return 'cover';
      case MediaFitEnum.fill:
        return 'fill';
      case MediaFitEnum.none:
        return 'none';
    }
  }

  String get displayName {
    switch (this) {
      case MediaFitEnum.contain:
        return 'Contain';
      case MediaFitEnum.cover:
        return 'Cover';
      case MediaFitEnum.fill:
        return 'Fill';
      case MediaFitEnum.none:
        return 'None';
    }
  }

  static MediaFitEnum fromString(String? value) {
    switch (value) {
      case 'cover':
        return MediaFitEnum.cover;
      case 'fill':
        return MediaFitEnum.fill;
      case 'none':
        return MediaFitEnum.none;
      case 'contain':
      default:
        return MediaFitEnum.contain;
    }
  }
}

/// Immutable snapshot of a Color in RGBA.
@immutable
class ColorRgbaSnapshot {
  const ColorRgbaSnapshot({
    required this.r,
    required this.g,
    required this.b,
    this.a = 255,
  });

  final int r;
  final int g;
  final int b;
  final int a;

  Color toColor() => Color.fromARGB(a, r, g, b);

  String toHexString() {
    final String red = r.toRadixString(16).padLeft(2, '0').toUpperCase();
    final String green = g.toRadixString(16).padLeft(2, '0').toUpperCase();
    final String blue = b.toRadixString(16).padLeft(2, '0').toUpperCase();
    return '#$red$green$blue';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'r': r,
    'g': g,
    'b': b,
    'a': a,
  };

  factory ColorRgbaSnapshot.fromMap(dynamic map) {
    if (map is Map<String, dynamic>) {
      return ColorRgbaSnapshot(
        r: (map['r'] as num?)?.toInt() ?? 0,
        g: (map['g'] as num?)?.toInt() ?? 0,
        b: (map['b'] as num?)?.toInt() ?? 0,
        a: (map['a'] as num?)?.toInt() ?? 255,
      );
    }
    return const ColorRgbaSnapshot(r: 0, g: 0, b: 0);
  }

  static const ColorRgbaSnapshot white = ColorRgbaSnapshot(
    r: 255,
    g: 255,
    b: 255,
  );
  static const ColorRgbaSnapshot black = ColorRgbaSnapshot(r: 0, g: 0, b: 0);
}

/// 2D transform snapshot of a scene node.
@immutable
class TransformSnapshot {
  const TransformSnapshot({
    required this.posX,
    required this.posY,
    required this.width,
    required this.height,
    this.scaleX = 1.0,
    this.scaleY = 1.0,
    this.rotationDeg = 0.0,
    this.anchorX = 0.5,
    this.anchorY = 0.5,
  });

  final double posX;
  final double posY;
  final double width;
  final double height;
  final double scaleX;
  final double scaleY;
  final double rotationDeg;
  final double anchorX;
  final double anchorY;

  TransformSnapshot copyWith({
    double? posX,
    double? posY,
    double? width,
    double? height,
    double? scaleX,
    double? scaleY,
    double? rotationDeg,
    double? anchorX,
    double? anchorY,
  }) {
    return TransformSnapshot(
      posX: posX ?? this.posX,
      posY: posY ?? this.posY,
      width: width ?? this.width,
      height: height ?? this.height,
      scaleX: scaleX ?? this.scaleX,
      scaleY: scaleY ?? this.scaleY,
      rotationDeg: rotationDeg ?? this.rotationDeg,
      anchorX: anchorX ?? this.anchorX,
      anchorY: anchorY ?? this.anchorY,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'position': <String, dynamic>{
      'type': 'static',
      'value': <String, dynamic>{'x': posX, 'y': posY},
    },
    'size': <String, dynamic>{'width': width, 'height': height},
    'scale': <String, dynamic>{
      'type': 'static',
      'value': <String, dynamic>{'x': scaleX, 'y': scaleY},
    },
    'rotation_deg': <String, dynamic>{'type': 'static', 'value': rotationDeg},
    'anchor': <String, dynamic>{'x': anchorX, 'y': anchorY},
  };

  factory TransformSnapshot.fromMap(dynamic map) {
    if (map is! Map<String, dynamic>) {
      return const TransformSnapshot(posX: 0, posY: 0, width: 100, height: 100);
    }

    double posX = 0;
    double posY = 0;
    final dynamic pos = map['position'];
    if (pos is Map<String, dynamic>) {
      final dynamic val = pos['value'];
      if (val is Map<String, dynamic>) {
        posX = (val['x'] as num?)?.toDouble() ?? 0;
        posY = (val['y'] as num?)?.toDouble() ?? 0;
      }
    }

    double width = 100;
    double height = 100;
    final dynamic size = map['size'];
    if (size is Map<String, dynamic>) {
      width = (size['width'] as num?)?.toDouble() ?? 100;
      height = (size['height'] as num?)?.toDouble() ?? 100;
    }

    double scaleX = 1.0;
    double scaleY = 1.0;
    final dynamic scale = map['scale'];
    if (scale is Map<String, dynamic>) {
      final dynamic val = scale['value'];
      if (val is Map<String, dynamic>) {
        scaleX = (val['x'] as num?)?.toDouble() ?? 1.0;
        scaleY = (val['y'] as num?)?.toDouble() ?? 1.0;
      }
    }

    double rotation = 0;
    final dynamic rot = map['rotation_deg'];
    if (rot is Map<String, dynamic>) {
      rotation = (rot['value'] as num?)?.toDouble() ?? 0;
    } else if (rot is num) {
      rotation = rot.toDouble();
    }

    double anchorX = 0.5;
    double anchorY = 0.5;
    final dynamic anchor = map['anchor'];
    if (anchor is Map<String, dynamic>) {
      anchorX = (anchor['x'] as num?)?.toDouble() ?? 0.5;
      anchorY = (anchor['y'] as num?)?.toDouble() ?? 0.5;
    }

    return TransformSnapshot(
      posX: posX,
      posY: posY,
      width: width,
      height: height,
      scaleX: scaleX,
      scaleY: scaleY,
      rotationDeg: rotation,
      anchorX: anchorX,
      anchorY: anchorY,
    );
  }
}

/// Sealed base class for node payloads.
sealed class NodeKindSnapshot {
  const NodeKindSnapshot();

  String get typeName;
  Map<String, dynamic> toJson();
}

/// Sentinel distinguishing an omitted optional argument from an explicit `null`.
const Object _unset = Object();

/// Text node payload snapshot.
final class TextNodeSnapshot extends NodeKindSnapshot {
  const TextNodeSnapshot({
    required this.text,
    required this.fontFamily,
    required this.fontSize,
    required this.fontWeight,
    required this.color,
    required this.alignment,
    required this.letterSpacing,
    required this.lineHeight,
    this.fontAssetId,
  });

  final String text;
  final String fontFamily;
  final double fontSize;
  final int fontWeight;
  final ColorRgbaSnapshot color;
  final TextAlignmentEnum alignment;
  final double letterSpacing;
  final double lineHeight;
  final String? fontAssetId;

  @override
  String get typeName => 'Text';

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'text': text,
    'font_family': fontFamily,
    'font_size': fontSize,
    'font_weight': fontWeight,
    'color': color.toJson(),
    'alignment': alignment.schemaValue,
    'letter_spacing': letterSpacing,
    'line_height': lineHeight,
    if (fontAssetId != null) 'font_asset_id': fontAssetId,
  };

  factory TextNodeSnapshot.fromMap(Map<String, dynamic> data) {
    return TextNodeSnapshot(
      text: data['text'] as String? ?? '',
      fontFamily: data['font_family'] as String? ?? 'Noto Sans',
      fontSize: (data['font_size'] as num?)?.toDouble() ?? 48.0,
      fontWeight: (data['font_weight'] as num?)?.toInt() ?? 400,
      color: ColorRgbaSnapshot.fromMap(data['color']),
      alignment: TextAlignmentEnum.fromString(data['alignment'] as String?),
      letterSpacing: (data['letter_spacing'] as num?)?.toDouble() ?? 0.0,
      lineHeight: (data['line_height'] as num?)?.toDouble() ?? 1.2,
      fontAssetId: data['font_asset_id'] as String?,
    );
  }

  /// Creates a copy of this [TextNodeSnapshot].
  ///
  /// For [fontAssetId]:
  /// - omit the argument to keep the existing `fontAssetId`;
  /// - pass a `String` to assign a project font asset ID;
  /// - explicitly pass `null` to clear `fontAssetId` (e.g. when switching to a builtin font).
  TextNodeSnapshot copyWith({
    String? text,
    String? fontFamily,
    double? fontSize,
    int? fontWeight,
    ColorRgbaSnapshot? color,
    TextAlignmentEnum? alignment,
    double? letterSpacing,
    double? lineHeight,
    Object? fontAssetId = _unset,
  }) {
    return TextNodeSnapshot(
      text: text ?? this.text,
      fontFamily: fontFamily ?? this.fontFamily,
      fontSize: fontSize ?? this.fontSize,
      fontWeight: fontWeight ?? this.fontWeight,
      color: color ?? this.color,
      alignment: alignment ?? this.alignment,
      letterSpacing: letterSpacing ?? this.letterSpacing,
      lineHeight: lineHeight ?? this.lineHeight,
      fontAssetId: identical(fontAssetId, _unset)
          ? this.fontAssetId
          : fontAssetId as String?,
    );
  }
}

/// Shape node payload snapshot.
final class ShapeNodeSnapshot extends NodeKindSnapshot {
  const ShapeNodeSnapshot({
    required this.shapeType,
    this.cornerRadius = 0.0,
    this.polygonSides = 3,
    this.starPoints = 5,
    this.innerRadiusRatio = 0.5,
    required this.fillType,
    required this.fillColor,
    required this.hasStroke,
    this.strokeColor = ColorRgbaSnapshot.black,
    this.strokeWidth = 1.0,
  });

  final String
  shapeType; // 'rectangle', 'rounded_rectangle', 'ellipse', 'polygon', 'star'
  final double cornerRadius;
  final int polygonSides;
  final int starPoints;
  final double innerRadiusRatio;
  final String fillType; // 'solid', 'none'
  final ColorRgbaSnapshot fillColor;
  final bool hasStroke;
  final ColorRgbaSnapshot strokeColor;
  final double strokeWidth;

  @override
  String get typeName => 'Shape';

  @override
  Map<String, dynamic> toJson() {
    Map<String, dynamic> shapeTypeMap;
    switch (shapeType) {
      case 'rounded_rectangle':
        shapeTypeMap = <String, dynamic>{
          'kind': 'rounded_rectangle',
          'corner_radius': cornerRadius,
        };
      case 'ellipse':
        shapeTypeMap = const <String, dynamic>{'kind': 'ellipse'};
      case 'polygon':
        shapeTypeMap = <String, dynamic>{
          'kind': 'polygon',
          'sides': polygonSides,
        };
      case 'star':
        shapeTypeMap = <String, dynamic>{
          'kind': 'star',
          'points': starPoints,
          'inner_radius_ratio': innerRadiusRatio,
        };
      case 'rectangle':
      default:
        shapeTypeMap = const <String, dynamic>{'kind': 'rectangle'};
    }

    Map<String, dynamic> fillMap;
    if (fillType == 'none') {
      fillMap = const <String, dynamic>{'type': 'none'};
    } else {
      fillMap = <String, dynamic>{'type': 'solid', 'color': fillColor.toJson()};
    }

    Map<String, dynamic>? strokeMap;
    if (hasStroke) {
      strokeMap = <String, dynamic>{
        'color': strokeColor.toJson(),
        'width': strokeWidth,
      };
    }

    return <String, dynamic>{
      'shape_type': shapeTypeMap,
      'fill': fillMap,
      'stroke': strokeMap,
    };
  }

  factory ShapeNodeSnapshot.fromMap(Map<String, dynamic> data) {
    String shapeType = 'rectangle';
    double cornerRadius = 0.0;
    int polygonSides = 3;
    int starPoints = 5;
    double innerRadiusRatio = 0.5;

    final dynamic st = data['shape_type'];
    if (st is Map<String, dynamic>) {
      shapeType = st['kind'] as String? ?? 'rectangle';
      cornerRadius = (st['corner_radius'] as num?)?.toDouble() ?? 0.0;
      polygonSides = (st['sides'] as num?)?.toInt() ?? 3;
      starPoints = (st['points'] as num?)?.toInt() ?? 5;
      innerRadiusRatio = (st['inner_radius_ratio'] as num?)?.toDouble() ?? 0.5;
    }

    String fillType = 'solid';
    ColorRgbaSnapshot fillColor = const ColorRgbaSnapshot(r: 79, g: 70, b: 229);
    final dynamic fill = data['fill'];
    if (fill is Map<String, dynamic>) {
      fillType = fill['type'] as String? ?? 'solid';
      fillColor = ColorRgbaSnapshot.fromMap(fill['color']);
    }

    bool hasStroke = false;
    ColorRgbaSnapshot strokeColor = ColorRgbaSnapshot.black;
    double strokeWidth = 1.0;
    final dynamic stroke = data['stroke'];
    if (stroke is Map<String, dynamic>) {
      hasStroke = true;
      strokeColor = ColorRgbaSnapshot.fromMap(stroke['color']);
      strokeWidth = (stroke['width'] as num?)?.toDouble() ?? 1.0;
    }

    return ShapeNodeSnapshot(
      shapeType: shapeType,
      cornerRadius: cornerRadius,
      polygonSides: polygonSides,
      starPoints: starPoints,
      innerRadiusRatio: innerRadiusRatio,
      fillType: fillType,
      fillColor: fillColor,
      hasStroke: hasStroke,
      strokeColor: strokeColor,
      strokeWidth: strokeWidth,
    );
  }

  ShapeNodeSnapshot copyWith({
    String? shapeType,
    double? cornerRadius,
    int? polygonSides,
    int? starPoints,
    double? innerRadiusRatio,
    String? fillType,
    ColorRgbaSnapshot? fillColor,
    bool? hasStroke,
    ColorRgbaSnapshot? strokeColor,
    double? strokeWidth,
  }) {
    return ShapeNodeSnapshot(
      shapeType: shapeType ?? this.shapeType,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      polygonSides: polygonSides ?? this.polygonSides,
      starPoints: starPoints ?? this.starPoints,
      innerRadiusRatio: innerRadiusRatio ?? this.innerRadiusRatio,
      fillType: fillType ?? this.fillType,
      fillColor: fillColor ?? this.fillColor,
      hasStroke: hasStroke ?? this.hasStroke,
      strokeColor: strokeColor ?? this.strokeColor,
      strokeWidth: strokeWidth ?? this.strokeWidth,
    );
  }
}

/// Image node payload snapshot.
final class ImageNodeSnapshot extends NodeKindSnapshot {
  const ImageNodeSnapshot({required this.assetId, required this.fit});

  final String assetId;
  final MediaFitEnum fit;

  @override
  String get typeName => 'Image';

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'kind': 'image',
    'data': <String, dynamic>{'asset_id': assetId, 'fit': fit.schemaValue},
  };

  factory ImageNodeSnapshot.fromMap(Map<String, dynamic> data) {
    return ImageNodeSnapshot(
      assetId: data['asset_id'] as String? ?? '',
      fit: MediaFitEnum.fromString(data['fit'] as String?),
    );
  }

  ImageNodeSnapshot copyWith({String? assetId, MediaFitEnum? fit}) {
    return ImageNodeSnapshot(
      assetId: assetId ?? this.assetId,
      fit: fit ?? this.fit,
    );
  }
}

/// Video node payload snapshot.
final class VideoNodeSnapshot extends NodeKindSnapshot {
  const VideoNodeSnapshot({
    required this.assetId,
    required this.fit,
    this.speed = 1.0,
    this.isMuted = false,
  });

  final String assetId;
  final MediaFitEnum fit;
  final double speed;
  final bool isMuted;

  @override
  String get typeName => 'Video';

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'kind': 'video',
    'data': <String, dynamic>{
      'asset_id': assetId,
      'fit': fit.schemaValue,
      'speed': speed,
      'is_muted': isMuted,
    },
  };

  factory VideoNodeSnapshot.fromMap(Map<String, dynamic> data) {
    return VideoNodeSnapshot(
      assetId: data['asset_id'] as String? ?? '',
      fit: MediaFitEnum.fromString(data['fit'] as String?),
      speed: (data['speed'] as num?)?.toDouble() ?? 1.0,
      isMuted: data['is_muted'] as bool? ?? false,
    );
  }
}

/// Group node payload snapshot.
final class GroupNodeSnapshot extends NodeKindSnapshot {
  const GroupNodeSnapshot({required this.childrenIds});

  final List<String> childrenIds;

  @override
  String get typeName => 'Group';

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'kind': 'group',
    'data': <String, dynamic>{'children_ids': childrenIds},
  };

  factory GroupNodeSnapshot.fromMap(Map<String, dynamic> data) {
    final List<dynamic>? list = data['children_ids'] as List<dynamic>?;
    return GroupNodeSnapshot(
      childrenIds: list != null
          ? list.map((e) => e.toString()).toList()
          : <String>[],
    );
  }
}

/// Unknown / fallback node payload.
final class UnknownNodeSnapshot extends NodeKindSnapshot {
  const UnknownNodeSnapshot(this.raw);

  final Map<String, dynamic> raw;

  @override
  String get typeName => 'Element';

  @override
  Map<String, dynamic> toJson() => raw;
}

/// Snapshot of an individual scene element.
@immutable
class NodeSnapshot {
  const NodeSnapshot({
    required this.id,
    required this.name,
    required this.isVisible,
    required this.isLocked,
    required this.zIndex,
    this.parentId,
    this.trackId,
    required this.blendMode,
    required this.opacity,
    required this.transform,
    required this.kind,
  });

  final String id;
  final String name;
  final bool isVisible;
  final bool isLocked;
  final int zIndex;
  final String? parentId;
  final String? trackId;
  final BlendModeEnum blendMode;
  final double opacity;
  final TransformSnapshot transform;
  final NodeKindSnapshot kind;

  /// Serializes this node snapshot to Kadra's Rust `SceneNode` JSON schema.
  Map<String, dynamic> toJson({required int sceneDurationUs}) {
    final Map<String, dynamic> kindJson;
    switch (kind) {
      case TextNodeSnapshot():
        kindJson = <String, dynamic>{'kind': 'text', 'data': kind.toJson()};
      case ShapeNodeSnapshot():
        kindJson = <String, dynamic>{'kind': 'shape', 'data': kind.toJson()};
      case ImageNodeSnapshot():
        kindJson = <String, dynamic>{'kind': 'image', 'data': kind.toJson()};
      case VideoNodeSnapshot():
        kindJson = <String, dynamic>{'kind': 'video', 'data': kind.toJson()};
      case GroupNodeSnapshot():
        kindJson = <String, dynamic>{'kind': 'group', 'data': kind.toJson()};
      case UnknownNodeSnapshot():
        kindJson = kind.toJson();
    }

    return <String, dynamic>{
      'id': id,
      'name': name,
      'time_range': <String, dynamic>{
        'start': 0,
        'duration': sceneDurationUs > 0 ? sceneDurationUs : 5000000,
      },
      'track_id': trackId,
      'parent_id': parentId,
      'transform': transform.toJson(),
      'opacity': <String, dynamic>{'type': 'static', 'value': opacity},
      'blend_mode': blendMode.schemaValue,
      'is_visible': isVisible,
      'is_locked': isLocked,
      'z_index': zIndex,
      'kind': kindJson,
    };
  }

  factory NodeSnapshot.fromMap(Map<String, dynamic> map) {
    final String id = map['id'] as String? ?? '';
    final String name = map['name'] as String? ?? 'Untitled';
    final bool isVisible = map['is_visible'] as bool? ?? true;
    final bool isLocked = map['is_locked'] as bool? ?? false;
    final int zIndex = (map['z_index'] as num?)?.toInt() ?? 0;
    final String? parentId = map['parent_id'] as String?;
    final String? trackId = map['track_id'] as String?;
    final BlendModeEnum blendMode = BlendModeEnum.fromString(
      map['blend_mode'] as String?,
    );

    double opacity = 1.0;
    final dynamic op = map['opacity'];
    if (op is Map<String, dynamic>) {
      opacity = (op['value'] as num?)?.toDouble() ?? 1.0;
    } else if (op is num) {
      opacity = op.toDouble();
    }

    final TransformSnapshot transform = TransformSnapshot.fromMap(
      map['transform'],
    );

    NodeKindSnapshot kind = UnknownNodeSnapshot(map);
    final dynamic rawKind = map['kind'];
    if (rawKind is Map<String, dynamic>) {
      final String? type = rawKind['kind'] as String?;
      final dynamic data = rawKind['data'];
      final Map<String, dynamic> dataMap = data is Map<String, dynamic>
          ? data
          : <String, dynamic>{};

      switch (type) {
        case 'text':
          kind = TextNodeSnapshot.fromMap(dataMap);
        case 'shape':
          kind = ShapeNodeSnapshot.fromMap(dataMap);
        case 'image':
          kind = ImageNodeSnapshot.fromMap(dataMap);
        case 'video':
          kind = VideoNodeSnapshot.fromMap(dataMap);
        case 'group':
          kind = GroupNodeSnapshot.fromMap(dataMap);
        default:
          kind = UnknownNodeSnapshot(rawKind);
      }
    } else if (map['type'] != null) {
      final String type = map['type'] as String;
      switch (type) {
        case 'text':
          kind = TextNodeSnapshot.fromMap(map);
        case 'shape':
          kind = ShapeNodeSnapshot.fromMap(map);
        case 'image':
          kind = ImageNodeSnapshot.fromMap(map);
        case 'video':
          kind = VideoNodeSnapshot.fromMap(map);
        case 'group':
          kind = GroupNodeSnapshot.fromMap(map);
      }
    }

    return NodeSnapshot(
      id: id,
      name: name,
      isVisible: isVisible,
      isLocked: isLocked,
      zIndex: zIndex,
      parentId: parentId,
      trackId: trackId,
      blendMode: blendMode,
      opacity: opacity,
      transform: transform,
      kind: kind,
    );
  }
}

/// Snapshot of a timeline track inside a scene.
@immutable
class TrackSnapshot {
  const TrackSnapshot({
    required this.id,
    required this.name,
    required this.zIndex,
    this.isVisible = true,
    this.isLocked = false,
  });

  final String id;
  final String name;
  final int zIndex;
  final bool isVisible;
  final bool isLocked;

  factory TrackSnapshot.fromMap(Map<String, dynamic> map) {
    return TrackSnapshot(
      id: map['id'] as String? ?? '',
      name: map['name'] as String? ?? 'Track',
      zIndex: (map['z_index'] as num?)?.toInt() ?? 0,
      isVisible: map['is_visible'] as bool? ?? true,
      isLocked: map['is_locked'] as bool? ?? false,
    );
  }
}

/// A single flattened row entry for rendering `LayerTreePanel` in deterministic
/// top-to-bottom visual stacking order.
@immutable
class LayerTreeEntry {
  const LayerTreeEntry({
    required this.node,
    required this.depth,
    required this.sceneIndex,
    required this.siblingIndexFromBottom,
    required this.siblingCount,
  });

  final NodeSnapshot node;
  final int depth;
  final int sceneIndex;
  final int siblingIndexFromBottom;
  final int siblingCount;
}

/// Snapshot of a scene / page.
@immutable
class SceneSnapshot {
  const SceneSnapshot({
    required this.id,
    required this.name,
    required this.durationUs,
    required this.nodes,
    this.tracks = const <TrackSnapshot>[],
  });

  final String id;
  final String name;
  final int durationUs;
  final List<NodeSnapshot> nodes;
  final List<TrackSnapshot> tracks;

  NodeSnapshot? findNode(String id) {
    for (final NodeSnapshot node in nodes) {
      if (node.id == id) return node;
    }
    return null;
  }

  /// Computes whether [nodeId] is effectively locked (itself or any ancestor group).
  ///
  /// Uses a visited set to guarantee termination on malformed cyclic hierarchies.
  /// Never serialized to the document.
  bool isNodeEffectivelyLocked(String nodeId) {
    final NodeSnapshot? node = findNode(nodeId);
    if (node == null) return false;
    if (node.isLocked) return true;

    final Set<String> visited = <String>{node.id};
    String? currParent = node.parentId;
    while (currParent != null) {
      if (!visited.add(currParent)) break;
      final NodeSnapshot? parent = findNode(currParent);
      if (parent == null) break;
      if (parent.isLocked) return true;
      currParent = parent.parentId;
    }
    return false;
  }

  /// Returns true when [nodeId] is locked through an ancestor group while its
  /// own `isLocked` flag is false.
  bool isNodeLockedByAncestor(String nodeId) {
    final NodeSnapshot? node = findNode(nodeId);
    if (node == null) return false;
    return !node.isLocked && isNodeEffectivelyLocked(nodeId);
  }

  /// Computes nesting depth of [nodeId] (0 = root level), guarded against cycles.
  int nodeDepth(String nodeId) {
    final NodeSnapshot? node = findNode(nodeId);
    if (node == null) return 0;
    int depth = 0;
    final Set<String> visited = <String>{node.id};
    String? currParent = node.parentId;
    while (currParent != null) {
      if (!visited.add(currParent)) break;
      final NodeSnapshot? parent = findNode(currParent);
      if (parent == null) break;
      depth++;
      currParent = parent.parentId;
    }
    return depth;
  }

  /// Deterministic `(track_z_index, track_idx)` sort key matching Rust `Scene::track_sort_key`.
  (int, int) trackSortKey(String? trackId) {
    if (trackId != null) {
      for (int i = 0; i < tracks.length; i++) {
        if (tracks[i].id == trackId) {
          return (tracks[i].zIndex, i);
        }
      }
    }
    return (0, 0x7fffffff);
  }

  /// Returns indices in [nodes] of root-level nodes sorted bottom-to-top,
  /// matching Rust `Scene::ordered_root_indices`.
  List<int> orderedRootIndices() {
    final Set<String> existing = <String>{
      for (final NodeSnapshot n in nodes) n.id,
    };
    final List<int> roots = <int>[];
    for (int i = 0; i < nodes.length; i++) {
      final String? pid = nodes[i].parentId;
      if (pid == null || !existing.contains(pid)) {
        roots.add(i);
      }
    }
    roots.sort((int a, int b) {
      final NodeSnapshot na = nodes[a];
      final NodeSnapshot nb = nodes[b];
      final (int tza, int tia) = trackSortKey(na.trackId);
      final (int tzb, int tib) = trackSortKey(nb.trackId);
      if (tza != tzb) return tza.compareTo(tzb);
      if (tia != tib) return tia.compareTo(tib);
      if (na.zIndex != nb.zIndex) return na.zIndex.compareTo(nb.zIndex);
      return a.compareTo(b);
    });
    return roots;
  }

  /// Returns indices in [nodes] of direct children of [parentId] sorted bottom-to-top,
  /// matching Rust `Scene::ordered_children_indices`.
  List<int> orderedChildrenIndices(String parentId) {
    final Map<String, int> childPos = <String, int>{};
    final NodeSnapshot? parent = findNode(parentId);
    if (parent != null && parent.kind is GroupNodeSnapshot) {
      final List<String> ids = (parent.kind as GroupNodeSnapshot).childrenIds;
      for (int i = 0; i < ids.length; i++) {
        childPos.putIfAbsent(ids[i], () => i);
      }
    }
    final List<int> children = <int>[];
    for (int i = 0; i < nodes.length; i++) {
      if (nodes[i].parentId == parentId) {
        children.add(i);
      }
    }
    children.sort((int a, int b) {
      final NodeSnapshot na = nodes[a];
      final NodeSnapshot nb = nodes[b];
      if (na.zIndex != nb.zIndex) return na.zIndex.compareTo(nb.zIndex);
      final int pa = childPos[na.id] ?? 0x7fffffff;
      final int pb = childPos[nb.id] ?? 0x7fffffff;
      if (pa != pb) return pa.compareTo(pb);
      return a.compareTo(b);
    });
    return children;
  }

  /// Returns indices in [nodes] in canonical bottom-to-top composition order,
  /// matching Rust `Scene::composition_order_indices`.
  List<int> compositionOrderIndices() {
    final List<int> result = <int>[];
    final Set<String> visited = <String>{};
    void visit(int idx) {
      final NodeSnapshot node = nodes[idx];
      if (!visited.add(node.id)) return;
      result.add(idx);
      for (final int childIdx in orderedChildrenIndices(node.id)) {
        visit(childIdx);
      }
    }

    for (final int rootIdx in orderedRootIndices()) {
      visit(rootIdx);
    }
    for (int i = 0; i < nodes.length; i++) {
      if (visited.add(nodes[i].id)) {
        result.add(i);
      }
    }
    return result;
  }

  /// Builds top-to-bottom entries for `LayerTreePanel` display matching the exact
  /// visual stacking order (top-most layer on top, group children nested beneath their group).
  List<LayerTreeEntry> buildLayerTreeEntries() {
    final List<LayerTreeEntry> entries = <LayerTreeEntry>[];
    final Set<String> visited = <String>{};

    // Precompute root sibling counts per track_id for accurate scope indexing
    final Map<String?, List<int>> rootsByTrack = <String?, List<int>>{};
    final List<int> allRoots = orderedRootIndices();
    for (final int idx in allRoots) {
      final String? tid = nodes[idx].trackId;
      rootsByTrack.putIfAbsent(tid, () => <int>[]).add(idx);
    }

    void emitBranch(
      int nodeIdx,
      int depth,
      int siblingIndexFromBottom,
      int siblingCount,
    ) {
      final NodeSnapshot node = nodes[nodeIdx];
      if (!visited.add(node.id)) return;
      entries.add(
        LayerTreeEntry(
          node: node,
          depth: depth,
          sceneIndex: nodeIdx,
          siblingIndexFromBottom: siblingIndexFromBottom,
          siblingCount: siblingCount,
        ),
      );

      final List<int> children = orderedChildrenIndices(node.id);
      for (int i = children.length - 1; i >= 0; i--) {
        emitBranch(children[i], depth + 1, i, children.length);
      }
    }

    for (int i = allRoots.length - 1; i >= 0; i--) {
      final int idx = allRoots[i];
      final String? tid = nodes[idx].trackId;
      final List<int> trackSiblings = rootsByTrack[tid] ?? <int>[idx];
      final int sibFromBottom = trackSiblings.indexOf(idx);
      emitBranch(
        idx,
        0,
        sibFromBottom >= 0 ? sibFromBottom : 0,
        trackSiblings.length,
      );
    }

    // Safety fallback for any malformed cyclic nodes
    for (int i = nodes.length - 1; i >= 0; i--) {
      if (visited.add(nodes[i].id)) {
        entries.add(
          LayerTreeEntry(
            node: nodes[i],
            depth: 0,
            sceneIndex: i,
            siblingIndexFromBottom: 0,
            siblingCount: 1,
          ),
        );
      }
    }

    return entries;
  }

  factory SceneSnapshot.fromMap(Map<String, dynamic> map) {
    final String id = map['id'] as String? ?? '';
    final String name = map['name'] as String? ?? 'Page';
    final int durationUs = (map['duration'] as num?)?.toInt() ?? 5000000;

    final List<dynamic>? rawTracks = map['tracks'] as List<dynamic>?;
    final List<TrackSnapshot> tracks = <TrackSnapshot>[];
    if (rawTracks != null) {
      for (final dynamic item in rawTracks) {
        if (item is Map<String, dynamic>) {
          tracks.add(TrackSnapshot.fromMap(item));
        }
      }
    }

    final List<dynamic>? rawNodes = map['nodes'] as List<dynamic>?;
    final List<NodeSnapshot> nodes = <NodeSnapshot>[];
    if (rawNodes != null) {
      for (final dynamic item in rawNodes) {
        if (item is Map<String, dynamic>) {
          nodes.add(NodeSnapshot.fromMap(item));
        }
      }
    }

    return SceneSnapshot(
      id: id,
      name: name,
      durationUs: durationUs,
      nodes: nodes,
      tracks: tracks,
    );
  }
}

/// Canvas global settings snapshot.
@immutable
class CanvasSettingsSnapshot {
  const CanvasSettingsSnapshot({
    required this.width,
    required this.height,
    required this.backgroundColor,
    this.colorSpace = 'srgb',
    this.fps = 30.0,
    this.mode = 'design',
  });

  final int width;
  final int height;
  final ColorRgbaSnapshot backgroundColor;
  final String colorSpace;
  final double fps;
  final String mode;

  factory CanvasSettingsSnapshot.fromMap(dynamic map) {
    if (map is! Map<String, dynamic>) {
      return const CanvasSettingsSnapshot(
        width: 1080,
        height: 1080,
        backgroundColor: ColorRgbaSnapshot.white,
      );
    }

    final int width = (map['width'] as num?)?.toInt() ?? 1080;
    final int height = (map['height'] as num?)?.toInt() ?? 1080;
    final ColorRgbaSnapshot bg = ColorRgbaSnapshot.fromMap(
      map['background_color'],
    );
    final String colorSpace = map['color_space'] as String? ?? 'srgb';
    final String mode = map['mode'] as String? ?? 'design';

    double fps = 30.0;
    final dynamic fr = map['frame_rate'];
    if (fr is Map<String, dynamic>) {
      final num? numVal = fr['numerator'] as num?;
      final num? denVal = fr['denominator'] as num?;
      if (numVal != null && denVal != null && denVal > 0) {
        fps = numVal / denVal;
      }
    }

    return CanvasSettingsSnapshot(
      width: width,
      height: height,
      backgroundColor: bg,
      colorSpace: colorSpace,
      fps: fps,
      mode: mode,
    );
  }
}

/// Complete parsed immutable document snapshot.
@immutable
class DocumentSnapshot {
  const DocumentSnapshot({
    required this.id,
    required this.title,
    required this.schemaVersion,
    required this.settings,
    required this.scenes,
  });

  final String id;
  final String title;
  final int schemaVersion;
  final CanvasSettingsSnapshot settings;
  final List<SceneSnapshot> scenes;

  SceneSnapshot? get primaryScene => scenes.isNotEmpty ? scenes.first : null;

  List<NodeSnapshot> get primarySceneNodes =>
      primaryScene != null ? primaryScene!.nodes : <NodeSnapshot>[];

  NodeSnapshot? findNode(String nodeId) {
    for (final SceneSnapshot scene in scenes) {
      final NodeSnapshot? match = scene.findNode(nodeId);
      if (match != null) return match;
    }
    return null;
  }

  factory DocumentSnapshot.fromJson(Map<String, dynamic> json) {
    final String id = json['id'] as String? ?? '';
    final String title = json['title'] as String? ?? 'Untitled';
    final int schemaVersion = (json['schema_version'] as num?)?.toInt() ?? 1;
    final CanvasSettingsSnapshot settings = CanvasSettingsSnapshot.fromMap(
      json['settings'],
    );

    final List<dynamic>? rawScenes = json['scenes'] as List<dynamic>?;
    final List<SceneSnapshot> scenes = <SceneSnapshot>[];
    if (rawScenes != null) {
      for (final dynamic item in rawScenes) {
        if (item is Map<String, dynamic>) {
          scenes.add(SceneSnapshot.fromMap(item));
        }
      }
    }

    return DocumentSnapshot(
      id: id,
      title: title,
      schemaVersion: schemaVersion,
      settings: settings,
      scenes: scenes,
    );
  }
}
