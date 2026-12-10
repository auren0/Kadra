import 'dart:async';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

import '../projects/models/project_summary.dart';
import '../projects/project_auto_saver.dart';
import '../projects/project_repository.dart';
import '../projects/project_storage_path.dart';
import '../projects/projects_provider.dart';
import '../providers.dart';
import 'canvas_viewport.dart';
import 'canvas_viewport_controller.dart';
import 'controller/canvas_editor_controller.dart';
import 'inspector/context_inspector.dart';
import 'panels/layer_tree_panel.dart';
import 'selection/canvas_selection_model.dart';
import 'widgets/insert_image_dialog.dart';

/// Fullscreen canvas editing view bound to an active project, document session,
/// render session, layer stack panel, and context-sensitive property inspector.
class CanvasViewportScreen extends ConsumerStatefulWidget {
  const CanvasViewportScreen({
    super.key,
    required this.projectId,
    this.onClose,
  });

  /// The unique ID of the project opened in the editor.
  final String projectId;

  /// Callback when the user closes the editor and returns to Project Hub.
  final VoidCallback? onClose;

  @override
  ConsumerState<CanvasViewportScreen> createState() =>
      _CanvasViewportScreenState();
}

class _CanvasViewportScreenState extends ConsumerState<CanvasViewportScreen> {
  final CanvasViewportController _viewportController =
      CanvasViewportController();
  final CanvasSelectionModel _selectionModel = CanvasSelectionModel();
  CanvasEditorController? _editorController;
  EngineRenderSession? _session;
  EngineDocumentSession? _documentSession;
  ProjectAutoSaver? _autoSaver;
  AppLifecycleListener? _lifecycleListener;
  ProjectSummary? _projectSummary;
  String _assetStoreRoot = '';
  int _lastObservedDocRevision = 0;
  bool _isClosing = false;
  bool _loading = true;
  String? _error;
  bool _canUndo = false;
  bool _canRedo = false;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onExitRequested: _handleAppExitRequested,
      onPause: _flushOnBackground,
      onInactive: _flushOnBackground,
      onHide: _flushOnBackground,
    );
    _openSession();
  }

  @override
  void dispose() {
    _lifecycleListener?.dispose();
    _autoSaver?.removeListener(_onAutoSaverChanged);
    _autoSaver?.dispose();
    _editorController?.dispose();
    _documentSession?.close();
    _session?.close();
    _selectionModel.dispose();
    _viewportController.dispose();
    super.dispose();
  }

  Future<AppExitResponse> _handleAppExitRequested() async {
    if (_autoSaver != null && _autoSaver!.isDirty) {
      await _autoSaver!.flush();
    }
    return AppExitResponse.exit;
  }

  void _flushOnBackground() {
    if (_autoSaver != null && _autoSaver!.isDirty) {
      unawaited(_autoSaver!.flush());
    }
  }

  void _onAutoSaverChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _openSession() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final ProjectRepository repo = ref.read(projectRepositoryProvider);
      final ProjectSummary? project = await repo.getProject(widget.projectId);

      if (project == null) {
        setState(() {
          _loading = false;
          _error = 'Project "${widget.projectId}" not found';
        });
        return;
      }

      _projectSummary = project;

      final EngineGateway gateway = ref.read(engineGatewayProvider);
      final RenderGateway? renderGateway = gateway.renderGateway;
      final DocumentGateway? documentGateway = gateway.documentGateway;

      if (renderGateway == null) {
        setState(() {
          _loading = false;
          _error =
              'Active engine does not support rendering (${gateway.runtimeType})';
        });
        return;
      }

      EngineDocumentSession? docSession;
      if (documentGateway != null) {
        final String? savedJson = await repo.loadProjectJson(project.id);
        if (savedJson != null && savedJson.isNotEmpty) {
          docSession = await documentGateway.openDocument(json: savedJson);
        } else {
          try {
            docSession = await documentGateway.createSampleDocument(
              id: project.id,
              title: project.title,
            );
          } catch (_) {
            try {
              docSession = await documentGateway.createDocument(
                id: project.id,
                title: project.title,
                width: project.width,
                height: project.height,
              );
            } catch (_) {}
          }
        }
      }

      EngineRenderSession? session;
      if (docSession != null) {
        try {
          final String projectJson = await docSession.getJson();
          session = await renderGateway.openSessionFromJson(
            projectJson: projectJson,
            width: project.width,
            height: project.height,
          );
        } catch (_) {}
      }

      session ??= await renderGateway.openEmptySession(
        title: project.title,
        width: project.width,
        height: project.height,
      );

      final String assetStoreRoot = _resolveAssetStoreRoot(gateway);
      _assetStoreRoot = assetStoreRoot;
      if (assetStoreRoot.isNotEmpty) {
        // Restore project fonts and images asynchronously; missing/corrupt files
        // are non-fatal and render clear fallbacks/placeholders.
        try {
          await session.syncProjectFonts(assetStoreRoot: assetStoreRoot);
        } catch (_) {}
        try {
          await session.syncProjectImages(assetStoreRoot: assetStoreRoot);
        } catch (_) {}
      }

      if (!mounted) {
        docSession?.close();
        session.close();
        return;
      }

      CanvasEditorController? editorCtrl;
      ProjectAutoSaver? autoSaver;
      if (docSession != null) {
        editorCtrl = CanvasEditorController(
          documentSession: docSession,
          renderSession: session,
          selectionModel: _selectionModel,
          viewportController: _viewportController,
        );
        await editorCtrl.initialize();
        _lastObservedDocRevision = editorCtrl.documentRevision;
        editorCtrl.addListener(_onEditorControllerChanged);

        final EngineDocumentSession activeDocSession = docSession;
        autoSaver = ProjectAutoSaver(
          supplyJson: activeDocSession.getJson,
          persistJson: (String json) async {
            await repo.saveProjectJson(project.id, json);
          },
          isPersistent: repo.isPersistent,
        );
        autoSaver.addListener(_onAutoSaverChanged);
      }

      setState(() {
        _documentSession = docSession;
        _session = session;
        _editorController = editorCtrl;
        _autoSaver = autoSaver;
        _loading = false;
        _error = null;
      });

      _updateUndoRedo();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  String _resolveAssetStoreRoot(EngineGateway gateway) {
    if (kIsWeb) return '';
    if (gateway is NativeEngineGateway && gateway.storageDir.isNotEmpty) {
      return '${gateway.storageDir}/assets';
    }
    final String base = defaultProjectStorageDir();
    if (base.isEmpty) return '';
    return '$base/assets';
  }

  void _openInsertImageDialog() {
    final CanvasEditorController? ctrl = _editorController;
    if (ctrl == null) return;
    unawaited(
      showInsertImageDialog(
        context,
        onSelectAsset: (AssetRecord asset) async {
          await ctrl.addImageFromAsset(asset, assetStoreRoot: _assetStoreRoot);
        },
      ),
    );
  }

  void _onEditorControllerChanged() {
    final CanvasEditorController? ctrl = _editorController;
    if (ctrl != null &&
        !ctrl.isGestureActive &&
        ctrl.documentRevision != _lastObservedDocRevision) {
      _lastObservedDocRevision = ctrl.documentRevision;
      _autoSaver?.markDirty();
    }
    if (mounted) {
      setState(() {
        _canUndo = _editorController?.canUndo ?? false;
        _canRedo = _editorController?.canRedo ?? false;
      });
    }
  }

  Future<void> _updateUndoRedo() async {
    if (_editorController != null) {
      setState(() {
        _canUndo = _editorController!.canUndo;
        _canRedo = _editorController!.canRedo;
      });
      return;
    }
    if (_documentSession == null) return;
    try {
      final bool canUndo = await _documentSession!.canUndo();
      final bool canRedo = await _documentSession!.canRedo();
      if (mounted) {
        setState(() {
          _canUndo = canUndo;
          _canRedo = canRedo;
        });
      }
    } catch (_) {}
  }

  Future<void> _handleUndo() async {
    if (_editorController != null) {
      await _editorController!.undo();
      return;
    }
    if (_documentSession == null) return;
    try {
      await _documentSession!.undo();
      if (_session != null) {
        final String json = await _documentSession!.getJson();
        await _session!.updateDocument(json);
      }
      await _updateUndoRedo();
    } catch (_) {}
  }

  Future<void> _handleRedo() async {
    if (_editorController != null) {
      await _editorController!.redo();
      return;
    }
    if (_documentSession == null) return;
    try {
      await _documentSession!.redo();
      if (_session != null) {
        final String json = await _documentSession!.getJson();
        await _session!.updateDocument(json);
      }
      await _updateUndoRedo();
    } catch (_) {}
  }

  bool _isEditingTextInput() {
    final BuildContext? focusCtx = FocusManager.instance.primaryFocus?.context;
    if (focusCtx == null) return false;
    if (focusCtx.widget is EditableText) return true;
    return focusCtx.findAncestorStateOfType<EditableTextState>() != null;
  }

  KeyEventResult _handleEditorKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final LogicalKeyboardKey key = event.logicalKey;
    if (key != LogicalKeyboardKey.delete &&
        key != LogicalKeyboardKey.backspace) {
      return KeyEventResult.ignored;
    }
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed) {
      return KeyEventResult.ignored;
    }
    if (_isEditingTextInput()) {
      return KeyEventResult.ignored;
    }
    final CanvasEditorController? ctrl = _editorController;
    if (ctrl == null || !ctrl.canDeleteSelection) {
      return KeyEventResult.ignored;
    }
    unawaited(ctrl.deleteSelection());
    return KeyEventResult.handled;
  }

  Future<void> _handleClose() async {
    if (_isClosing) return;
    _isClosing = true;
    try {
      if (_autoSaver != null) {
        final bool saved = await _autoSaver!.flush();
        if (!saved) {
          return;
        }
      }
      ref.invalidate(projectsListProvider);
      if (!mounted) return;
      ref.read(activeProjectIdProvider.notifier).close();
      widget.onClose?.call();
    } finally {
      _isClosing = false;
    }
  }

  void _forceCloseWithoutSaving() {
    ref.invalidate(projectsListProvider);
    ref.read(activeProjectIdProvider.notifier).close();
    widget.onClose?.call();
  }

  String? _buildSaveStatusLabel() {
    final ProjectAutoSaver? saver = _autoSaver;
    if (saver == null) return null;
    if (saver.lastError != null) return 'Save failed';
    if (!saver.isPersistent) {
      return kIsWeb ? 'Web (not saved)' : 'In-memory (not saved)';
    }
    if (saver.isSaving) return 'Saving…';
    if (saver.isDirty) return 'Unsaved';
    if (saver.lastSavedAt != null) return 'Saved';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    final String title = _projectSummary?.title ?? 'Editing Project';
    final int width = _projectSummary?.width ?? 1080;
    final int height = _projectSummary?.height ?? 1080;

    final bool isLayersOpen = _editorController?.isLayersPanelOpen ?? false;
    final bool isInspectorOpen =
        _editorController?.isInspectorPanelOpen ?? false;
    final bool canDelete = _editorController?.canDeleteSelection ?? false;

    return Focus(
      onKeyEvent: _handleEditorKeyEvent,
      child: Container(
        key: const ValueKey<String>('canvas-viewport-screen'),
        color: colors.background,
        child: Column(
          children: <Widget>[
            // Top Navigation / Header Toolbar
            Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border(bottom: BorderSide(color: colors.border)),
              ),
              child: Row(
                children: <Widget>[
                  // Back Button
                  AppIconButton(
                    icon: AppIcons.chevronLeft,
                    semanticLabel: 'Back to Project Hub',
                    onPressed: _handleClose,
                  ),
                  const SizedBox(width: AppSpacing.sm),

                  // Project Title
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          title,
                          style: theme.typography.bodyStrong,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Row(
                          children: <Widget>[
                            Text(
                              '$width × $height px',
                              style: theme.typography.caption.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                            if (_buildSaveStatusLabel()
                                case final String statusLabel) ...<Widget>[
                              const SizedBox(width: AppSpacing.xs),
                              Flexible(
                                child: Text(
                                  '· $statusLabel',
                                  key: const ValueKey<String>(
                                    'project-save-status',
                                  ),
                                  style: theme.typography.caption.copyWith(
                                    color: _autoSaver?.lastError != null
                                        ? colors.danger
                                        : colors.textSecondary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Layers Panel Toggle Button
                  AppIconButton(
                    icon: AppIcons.layers,
                    selected: isLayersOpen,
                    semanticLabel: 'Toggle Layers Panel',
                    onPressed: _editorController?.toggleLayersPanel,
                  ),
                  const SizedBox(width: AppSpacing.xs),

                  // Context Inspector Toggle Button
                  AppIconButton(
                    icon: AppIcons.settings,
                    selected: isInspectorOpen,
                    semanticLabel: 'Toggle Context Inspector',
                    onPressed: _editorController?.toggleInspectorPanel,
                  ),
                  const SizedBox(width: AppSpacing.sm),

                  // Canvas dimensions badge
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xxs,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceHover,
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                      border: Border.all(color: colors.border),
                    ),
                    child: Text(
                      '$width×$height',
                      style: theme.typography.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),

                  // Undo Button
                  AppIconButton(
                    icon: AppIcons.undo,
                    semanticLabel: 'Undo',
                    onPressed: _canUndo ? _handleUndo : null,
                  ),
                  const SizedBox(width: AppSpacing.xs),

                  // Redo Button
                  AppIconButton(
                    icon: AppIcons.redo,
                    semanticLabel: 'Redo',
                    onPressed: _canRedo ? _handleRedo : null,
                  ),
                  const SizedBox(width: AppSpacing.sm),

                  // Close Editor
                  AppIconButton(
                    icon: AppIcons.close,
                    semanticLabel: 'Close Editor',
                    onPressed: _handleClose,
                  ),
                ],
              ),
            ),

            // Element Creation & Delete Toolbar
            if (_editorController != null)
              Container(
                key: const ValueKey<String>('canvas-element-toolbar'),
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceSunken,
                  border: Border(bottom: BorderSide(color: colors.border)),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      AppButton(
                        key: const ValueKey<String>('toolbar-add-rectangle'),
                        label: 'Rectangle',
                        icon: AppIcons.shapes,
                        variant: AppButtonVariant.secondary,
                        onPressed: () {
                          unawaited(_editorController!.addRectangle());
                        },
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      AppButton(
                        key: const ValueKey<String>('toolbar-add-ellipse'),
                        label: 'Ellipse',
                        icon: AppIcons.shapes,
                        variant: AppButtonVariant.secondary,
                        onPressed: () {
                          unawaited(_editorController!.addEllipse());
                        },
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      AppButton(
                        key: const ValueKey<String>('toolbar-add-text'),
                        label: 'Text',
                        icon: AppIcons.text,
                        variant: AppButtonVariant.secondary,
                        onPressed: () {
                          unawaited(_editorController!.addText());
                        },
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      AppButton(
                        key: const ValueKey<String>('toolbar-add-image'),
                        label: 'Image',
                        icon: AppIcons.image,
                        variant: AppButtonVariant.secondary,
                        onPressed: _openInsertImageDialog,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Container(width: 1, height: 24, color: colors.border),
                      const SizedBox(width: AppSpacing.md),
                      AppButton(
                        key: const ValueKey<String>('toolbar-delete-selection'),
                        label: 'Delete',
                        icon: AppIcons.delete,
                        variant: AppButtonVariant.danger,
                        onPressed: canDelete
                            ? () {
                                unawaited(_editorController!.deleteSelection());
                              }
                            : null,
                      ),
                    ],
                  ),
                ),
              ),

            // Visible Save Error Banner (never silent)
            if (_autoSaver?.lastError != null)
              Container(
                key: const ValueKey<String>('project-save-error-banner'),
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border(bottom: BorderSide(color: colors.danger)),
                ),
                child: Row(
                  children: <Widget>[
                    AppIcon(
                      AppIcons.error,
                      size: AppIconSize.sm,
                      color: colors.danger,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Save failed (previous version intact): ${_autoSaver!.lastError}',
                        style: theme.typography.caption.copyWith(
                          color: colors.danger,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    AppButton(
                      label: 'Retry',
                      variant: AppButtonVariant.secondary,
                      onPressed: () {
                        unawaited(_autoSaver?.retry());
                      },
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    AppButton(
                      label: 'Close',
                      variant: AppButtonVariant.ghost,
                      onPressed: _forceCloseWithoutSaving,
                    ),
                  ],
                ),
              ),

            // Main Viewport & Panels Area
            Expanded(child: _buildBody(theme)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(AppThemeData theme) {
    final AppColors colors = theme.colors;

    if (_loading) {
      return Center(
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(color: colors.border),
          ),
          child: Text(
            'Loading project canvas...',
            style: theme.typography.body,
          ),
        ),
      );
    }

    if (_error != null) {
      return Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 440),
          padding: const EdgeInsets.all(AppSpacing.xl),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(color: colors.danger),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AppIcon(AppIcons.error, color: colors.danger),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Failed to Open Canvas',
                style: theme.typography.heading.copyWith(color: colors.danger),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                _error!,
                style: theme.typography.caption.copyWith(
                  color: colors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  AppButton(
                    label: 'Return to Hub',
                    variant: AppButtonVariant.secondary,
                    onPressed: _handleClose,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  AppButton(label: 'Retry', onPressed: _openSession),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (_editorController == null) {
      return CanvasViewport(
        session: _session!,
        documentSession: _documentSession,
        selectionModel: _selectionModel,
        controller: _viewportController,
      );
    }

    final CanvasEditorController ctrl = _editorController!;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool isWide = constraints.maxWidth >= 960;

        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Left Pane: Layer Tree Panel
              if (ctrl.isLayersPanelOpen) ...<Widget>[
                SizedBox(
                  width: 260,
                  child: LayerTreePanel(
                    controller: ctrl,
                    onClose: ctrl.toggleLayersPanel,
                  ),
                ),
                Container(width: 1, color: colors.border),
              ],

              // Center Canvas Viewport
              Expanded(
                child: CanvasViewport(
                  session: _session!,
                  documentSession: _documentSession,
                  editorController: ctrl,
                  selectionModel: _selectionModel,
                  controller: _viewportController,
                  sceneId: ctrl.activeSceneId,
                ),
              ),

              // Right Pane: Context Inspector
              if (ctrl.isInspectorPanelOpen) ...<Widget>[
                Container(width: 1, color: colors.border),
                SizedBox(
                  width: 290,
                  child: ContextInspector(
                    controller: ctrl,
                    onClose: ctrl.toggleInspectorPanel,
                  ),
                ),
              ],
            ],
          );
        }

        // Compact Layout (< 960px)
        return Stack(
          children: <Widget>[
            // Canvas Viewport fills entire area
            Positioned.fill(
              child: CanvasViewport(
                session: _session!,
                documentSession: _documentSession,
                editorController: ctrl,
                selectionModel: _selectionModel,
                controller: _viewportController,
                sceneId: ctrl.activeSceneId,
              ),
            ),

            // Left Drawer (Layer Stack)
            if (ctrl.isLayersPanelOpen)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 280,
                child: Container(
                  decoration: BoxDecoration(
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: colors.scrim.withValues(alpha: 0.35),
                        blurRadius: 16,
                        offset: const Offset(4, 0),
                      ),
                    ],
                  ),
                  child: LayerTreePanel(
                    controller: ctrl,
                    onClose: ctrl.toggleLayersPanel,
                  ),
                ),
              ),

            // Right Drawer (Inspector)
            if (ctrl.isInspectorPanelOpen)
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: 290,
                child: Container(
                  decoration: BoxDecoration(
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: colors.scrim.withValues(alpha: 0.35),
                        blurRadius: 16,
                        offset: const Offset(-4, 0),
                      ),
                    ],
                  ),
                  child: ContextInspector(
                    controller: ctrl,
                    onClose: ctrl.toggleInspectorPanel,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
