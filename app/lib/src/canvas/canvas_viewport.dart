import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

import 'canvas_viewport_controller.dart';
import 'controller/canvas_editor_controller.dart';
import 'gizmos/canvas_overlay_painter.dart';
import 'interaction/canvas_interaction_controller.dart';
import 'pixel_grid_painter.dart';
import 'selection/canvas_selection_model.dart';
import 'texture_bridge.dart';

/// Interactive 2D canvas viewport displaying frames rendered by the Kadra engine.
///
/// Features:
/// - External Flutter Texture (`Texture(textureId: id)`) on supported desktop platforms.
/// - In-memory image fallback for Web, headless, and widget testing environments.
/// - Pan via pointer drag and cursor-centric zoom via scroll wheel or touch pinch.
/// - Subpixel-stable background pixel grid (`PixelGridPainter`).
/// - Floating zoom controls bar with fit-to-screen and 100% reset.
class CanvasViewport extends StatefulWidget {
  const CanvasViewport({
    super.key,
    required this.session,
    this.documentSession,
    this.editorController,
    this.selectionModel,
    this.controller,
    this.sceneId,
    this.timestampUs = 0,
    this.showGrid = true,
    this.showControls = true,
  });

  /// The active rendering session supplying rasterized frames.
  final EngineRenderSession session;

  /// Optional active document session for editing operations and gestures.
  final EngineDocumentSession? documentSession;

  /// Optional workspace editor controller for bidirectional document sync.
  final CanvasEditorController? editorController;

  /// Optional selection model. If null, a local model is managed.
  final CanvasSelectionModel? selectionModel;

  /// Optional external viewport controller. If null, a local one is created.
  final CanvasViewportController? controller;

  /// Optional ID of the specific scene to render. If null, renders primary scene.
  final String? sceneId;

  /// Timestamp in microseconds to evaluate the scene at.
  final int timestampUs;

  /// Whether to render the background pixel grid.
  final bool showGrid;

  /// Whether to show the floating zoom and navigation controls toolbar.
  final bool showControls;

  @override
  State<CanvasViewport> createState() => _CanvasViewportState();
}

class _CanvasViewportState extends State<CanvasViewport> {
  late CanvasViewportController _controller;
  bool _ownsController = false;

  CanvasInteractionController? _interactionController;
  CanvasSelectionModel? _selectionModel;
  bool _ownsSelectionModel = false;
  bool _isPanning = false;

  int _textureId = -1;
  ui.Image? _fallbackImage;
  bool _loading = true;
  String? _error;
  bool _initialFitDone = false;
  int _renderFrameSeq = 0;
  int _lastSeenDocRevision = -1;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      _controller = CanvasViewportController();
      _ownsController = true;
    }

    _controller.canvasSize = Size(
      widget.session.width.toDouble(),
      widget.session.height.toDouble(),
    );

    widget.editorController?.addListener(_onEditorControllerChanged);
    _lastSeenDocRevision = widget.editorController?.documentRevision ?? -1;

    _initInteractionController();
    _initTextureAndRender();
  }

  void _onEditorControllerChanged() {
    final CanvasEditorController? ctrl = widget.editorController;
    if (ctrl == null || !mounted) return;
    if (ctrl.documentRevision != _lastSeenDocRevision) {
      _lastSeenDocRevision = ctrl.documentRevision;
      _interactionController?.refreshBounds();
      _renderFrame();
    }
  }

  void _initInteractionController() {
    if (widget.documentSession != null) {
      if (widget.selectionModel != null) {
        _selectionModel = widget.selectionModel;
        _ownsSelectionModel = false;
      } else {
        _selectionModel = CanvasSelectionModel();
        _ownsSelectionModel = true;
      }

      _interactionController = CanvasInteractionController(
        documentSession: widget.documentSession!,
        renderSession: widget.session,
        viewportController: _controller,
        selectionModel: _selectionModel!,
        sceneId: widget.sceneId,
        onFrameRequested: _renderFrame,
        onDocumentMutated: () {
          widget.editorController?.reloadDocument();
        },
      );
    }
  }

  @override
  void didUpdateWidget(covariant CanvasViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.editorController != widget.editorController) {
      oldWidget.editorController?.removeListener(_onEditorControllerChanged);
      widget.editorController?.addListener(_onEditorControllerChanged);
      _lastSeenDocRevision = widget.editorController?.documentRevision ?? -1;
    }
    if (oldWidget.documentSession != widget.documentSession ||
        oldWidget.session != widget.session) {
      _interactionController?.dispose();
      if (_ownsSelectionModel) {
        _selectionModel?.dispose();
      }
      _initInteractionController();
    }

    if (oldWidget.session != widget.session) {
      _initialFitDone = false;
      _initTextureAndRender();
    } else if (oldWidget.sceneId != widget.sceneId ||
        oldWidget.timestampUs != widget.timestampUs) {
      if (oldWidget.sceneId != widget.sceneId) {
        _interactionController?.setSceneId(widget.sceneId);
      }
      _renderFrame();
    }
  }

  @override
  void dispose() {
    widget.editorController?.removeListener(_onEditorControllerChanged);
    _interactionController?.dispose();
    if (_ownsSelectionModel) {
      _selectionModel?.dispose();
    }

    if (_textureId > 0) {
      TextureBridge.instance.destroyTexture(_textureId);
      _textureId = -1;
    }
    _fallbackImage?.dispose();
    _fallbackImage = null;

    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _initTextureAndRender() {
    setState(() {
      _loading = true;
      _error = null;
    });

    if (TextureBridge.instance.isAvailable) {
      if (_textureId > 0) {
        TextureBridge.instance.destroyTexture(_textureId);
      }
      _textureId = TextureBridge.instance.createTexture();
    } else {
      _textureId = -1;
    }

    _renderFrame();
  }

  Future<void> _renderFrame() async {
    if (!mounted || widget.session.isClosed) return;
    final int seq = ++_renderFrameSeq;
    try {
      final RenderFrame frame = await widget.session.renderFrame(
        sceneId: widget.sceneId,
        timestampUs: widget.timestampUs,
      );

      // Discard stale frames if a newer render request superseded this one
      if (!mounted || seq != _renderFrameSeq) return;

      _controller.canvasSize = Size(
        frame.width.toDouble(),
        frame.height.toDouble(),
      );

      if (_textureId > 0) {
        TextureBridge.instance.updatePixels(
          _textureId,
          frame.rgbaBytes,
          frame.width,
          frame.height,
        );
        setState(() {
          _loading = false;
          _error = null;
        });
      } else {
        // Fallback for Web and headless/test environments
        final ui.ImmutableBuffer buffer =
            await ui.ImmutableBuffer.fromUint8List(frame.rgbaBytes);
        final ui.ImageDescriptor descriptor = ui.ImageDescriptor.raw(
          buffer,
          width: frame.width,
          height: frame.height,
          pixelFormat: ui.PixelFormat.rgba8888,
        );
        final ui.Codec codec = await descriptor.instantiateCodec();
        final ui.FrameInfo frameInfo = await codec.getNextFrame();
        if (!mounted || seq != _renderFrameSeq) {
          frameInfo.image.dispose();
          return;
        }
        setState(() {
          _fallbackImage?.dispose();
          _fallbackImage = frameInfo.image;
          _loading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (!mounted || seq != _renderFrameSeq) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      final double factor = event.scrollDelta.dy < 0 ? 1.15 : 0.85;
      _controller.zoom(factor, focalPoint: event.localPosition);
    }
  }

  void _onLayout(Size size) {
    _controller.viewportSize = size;
    if (!_initialFitDone &&
        size.width > 0 &&
        size.height > 0 &&
        widget.session.width > 0 &&
        widget.session.height > 0) {
      _initialFitDone = true;
      _controller.fitToScreen(
        viewportSize: size,
        canvasSize: Size(
          widget.session.width.toDouble(),
          widget.session.height.toDouble(),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    final Size canvasSize = Size(
      widget.session.width.toDouble(),
      widget.session.height.toDouble(),
    );

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size size = Size(constraints.maxWidth, constraints.maxHeight);
        _onLayout(size);

        return ClipRect(
          child: Container(
            key: const ValueKey<String>('canvas-viewport-root'),
            color: colors.background,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                // Interactive gesture area and canvas renderer
                if (_interactionController != null)
                  Focus(
                    autofocus: true,
                    onKeyEvent: (FocusNode node, KeyEvent event) {
                      _interactionController!.isShiftPressed =
                          HardwareKeyboard.instance.isShiftPressed;
                      _interactionController!.isAltPressed =
                          HardwareKeyboard.instance.isAltPressed;
                      _interactionController!.isCtrlPressed =
                          HardwareKeyboard.instance.isControlPressed;

                      if (event is KeyDownEvent &&
                          event.logicalKey == LogicalKeyboardKey.escape) {
                        _interactionController!.cancelActiveGesture();
                        return KeyEventResult.handled;
                      }
                      return KeyEventResult.ignored;
                    },
                    child: ListenableBuilder(
                      listenable: _interactionController!,
                      builder: (BuildContext context, Widget? child) {
                        return MouseRegion(
                          cursor: _interactionController!.currentCursor,
                          child: child,
                        );
                      },
                      child: Listener(
                        onPointerSignal: _handlePointerSignal,
                        onPointerDown: (PointerDownEvent event) {
                          if (event.buttons == kMiddleMouseButton) {
                            _isPanning = true;
                            return;
                          }
                          _interactionController!.onPointerDown(
                            event.localPosition,
                          );
                        },
                        onPointerMove: (PointerMoveEvent event) {
                          if (_isPanning) {
                            _controller.pan(event.delta);
                            return;
                          }
                          _interactionController!.onPointerMove(
                            event.localPosition,
                          );
                        },
                        onPointerUp: (PointerUpEvent event) {
                          if (_isPanning) {
                            _isPanning = false;
                            return;
                          }
                          _interactionController!.onPointerUp(
                            event.localPosition,
                          );
                        },
                        onPointerHover: (PointerHoverEvent event) {
                          _interactionController!.onPointerHover(
                            event.localPosition,
                          );
                        },
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            // Background pixel grid & canvas outline
                            if (widget.showGrid)
                              CustomPaint(
                                painter: PixelGridPainter(
                                  controller: _controller,
                                  canvasSize: canvasSize,
                                  gridColor: colors.border.withValues(
                                    alpha: 0.4,
                                  ),
                                  majorGridColor: colors.border,
                                  canvasBorderColor: colors.borderStrong,
                                ),
                              ),

                            // Canvas surface
                            if (!_loading && _error == null)
                              ListenableBuilder(
                                listenable: _controller,
                                builder: (BuildContext context, Widget? child) {
                                  return Transform(
                                    transform: _controller.transformMatrix,
                                    child: Align(
                                      alignment: Alignment.topLeft,
                                      child: SizedBox(
                                        width: canvasSize.width,
                                        height: canvasSize.height,
                                        child: child,
                                      ),
                                    ),
                                  );
                                },
                                child: _buildCanvasContent(canvasSize),
                              ),

                            // Selection Box, Transform Gizmos & Snapping Guides Overlay
                            ListenableBuilder(
                              listenable: _interactionController!,
                              builder: (BuildContext context, Widget? child) {
                                return CustomPaint(
                                  key: const ValueKey<String>(
                                    'canvas-interaction-overlay',
                                  ),
                                  painter: CanvasOverlayPainter(
                                    controller: _controller,
                                    selectionBox: _interactionController!
                                        .selectionBoundingBox,
                                    marqueeBox:
                                        _interactionController!.marqueeBox,
                                    snapGuides: _interactionController!
                                        .activeSnapGuides,
                                    accentColor: colors.accent,
                                    guideColor: const Color(0xFFFF2A8D),
                                    handleFillColor: colors.surface,
                                    isSelectionLocked: _interactionController!
                                        .isSelectionLocked,
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  Listener(
                    onPointerSignal: _handlePointerSignal,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanUpdate: (DragUpdateDetails details) {
                        _controller.pan(details.delta);
                      },
                      child: Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          // Background pixel grid & canvas outline
                          if (widget.showGrid)
                            CustomPaint(
                              painter: PixelGridPainter(
                                controller: _controller,
                                canvasSize: canvasSize,
                                gridColor: colors.border.withValues(alpha: 0.4),
                                majorGridColor: colors.border,
                                canvasBorderColor: colors.borderStrong,
                              ),
                            ),

                          // Canvas surface
                          if (!_loading && _error == null)
                            ListenableBuilder(
                              listenable: _controller,
                              builder: (BuildContext context, Widget? child) {
                                return Transform(
                                  transform: _controller.transformMatrix,
                                  child: Align(
                                    alignment: Alignment.topLeft,
                                    child: SizedBox(
                                      width: canvasSize.width,
                                      height: canvasSize.height,
                                      child: child,
                                    ),
                                  ),
                                );
                              },
                              child: _buildCanvasContent(canvasSize),
                            ),
                        ],
                      ),
                    ),
                  ),

                // Loading indicator
                if (_loading)
                  Center(
                    key: const ValueKey<String>('canvas-loading-indicator'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.md,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surface.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(AppRadii.md),
                        border: Border.all(color: colors.border),
                      ),
                      child: Text(
                        'Rendering canvas...',
                        style: theme.typography.body,
                      ),
                    ),
                  ),

                // Error display
                if (_error != null)
                  Center(
                    key: const ValueKey<String>('canvas-error-indicator'),
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 400),
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(AppRadii.md),
                        border: Border.all(color: colors.danger),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          AppIcon(AppIcons.error, color: colors.danger),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            'Render Error',
                            style: theme.typography.heading.copyWith(
                              color: colors.danger,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            _error!,
                            style: theme.typography.caption.copyWith(
                              color: colors.textSecondary,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          AppButton(label: 'Retry', onPressed: _renderFrame),
                        ],
                      ),
                    ),
                  ),

                // Floating Controls Bar
                if (widget.showControls)
                  Positioned(
                    bottom: AppSpacing.lg,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: _buildFloatingControls(theme, size, canvasSize),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCanvasContent(Size canvasSize) {
    if (_textureId > 0) {
      return Texture(
        key: ValueKey<String>('canvas-external-texture-$_textureId'),
        textureId: _textureId,
        filterQuality: FilterQuality.none,
      );
    }

    if (_fallbackImage != null) {
      return RawImage(
        key: const ValueKey<String>('canvas-fallback-image'),
        image: _fallbackImage,
        width: canvasSize.width,
        height: canvasSize.height,
        filterQuality: FilterQuality.none,
      );
    }

    return Container(
      key: const ValueKey<String>('canvas-empty-surface'),
      width: canvasSize.width,
      height: canvasSize.height,
      color: const Color(0xFFFFFFFF),
    );
  }

  Widget _buildFloatingControls(
    AppThemeData theme,
    Size viewportSize,
    Size canvasSize,
  ) {
    final AppColors colors = theme.colors;

    return Container(
      key: const ValueKey<String>('canvas-controls-bar'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: colors.border),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0x20000000),
            blurRadius: 12.0,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ListenableBuilder(
        listenable: _controller,
        builder: (BuildContext context, _) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              // Zoom out
              AppIconButton(
                icon: AppIcons.zoomOut,
                semanticLabel: 'Zoom Out',
                onPressed: () {
                  _controller.zoom(
                    1 / 1.25,
                    focalPoint: Offset(
                      viewportSize.width / 2,
                      viewportSize.height / 2,
                    ),
                  );
                },
              ),
              const SizedBox(width: AppSpacing.xxs),

              // Zoom percentage readout
              Container(
                constraints: const BoxConstraints(minWidth: 54),
                alignment: Alignment.center,
                child: Text(
                  '${_controller.zoomPercentage}%',
                  style: theme.typography.label,
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),

              // Zoom in
              AppIconButton(
                icon: AppIcons.zoomIn,
                semanticLabel: 'Zoom In',
                onPressed: () {
                  _controller.zoom(
                    1.25,
                    focalPoint: Offset(
                      viewportSize.width / 2,
                      viewportSize.height / 2,
                    ),
                  );
                },
              ),
              const SizedBox(width: AppSpacing.xs),

              // Fit to screen
              AppButton(
                label: 'Fit',
                variant: AppButtonVariant.ghost,
                onPressed: () {
                  _controller.fitToScreen(
                    viewportSize: viewportSize,
                    canvasSize: canvasSize,
                  );
                },
              ),
              const SizedBox(width: AppSpacing.xxs),

              // 100% Reset
              AppButton(
                label: '100%',
                variant: AppButtonVariant.ghost,
                onPressed: () {
                  _controller.resetZoom(
                    viewportSize: viewportSize,
                    canvasSize: canvasSize,
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}
