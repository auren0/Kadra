# P4-05 Stabilization & Regression Fixes (`docs/P4_05_STABILIZATION.md`)

Технический отчёт по этапу стабилизации **P4-05** перед переходом к **P4-06 (Multi-Page Artboards & Reusable JSON Templates)**. В рамках этапа устранены четыре подтверждённых дефекта технического аудита, обеспечена строгая асинхронная согласованность транзакций, добавлен полный регрессионный контур (Rust + Flutter `WidgetTester` + нативный Linux FFI end-to-end), а также исправлен выявленный при нативном тестировании дефект двойной инициализации `flutter_rust_bridge` в `NativeRenderGateway`.

---

## 1. Дефект №1 — Hierarchical Lock Propagation

### Причина возникновения
Проверка блокировки (`hit_test.rs`, `scene_graph.rs`, `CanvasInteractionController`, `CanvasEditorController`, `TransformSection`, `AlignmentSection`) опиралась исключительно на собственное поле `node.is_locked` и игнорировала блокировку родительской группы или более высоких предков в иерархии `parent_id`. В результате дочерние узлы внутри заблокированной группы оставались доступными для hit-testing, marquee selection, трансформации и редактирования геометрии.

### Внесённые исправления
- **Rust (`kadra_render` & `kadra_core`):**
  - В `rust/crates/kadra_render/src/scene_graph.rs` добавлены `ResolvedHierarchy` и цикл-безопасная функция `is_node_effectively_locked` (с защитой `HashSet<&str>` от циклических ссылок).
  - `resolve_hierarchy` вычисляет `effective_visible` и `effective_locked` по всей цепочке предков произвольной глубины. При этом `prepare_scene` **не фильтрует** заблокированные узлы — их визуальные пиксели остаются неизменными.
  - В `rust/crates/kadra_render/src/hit_test.rs` структура `NodeBoundsInfo` расширена вычисляемым полем `effective_locked: bool` (собственный `is_locked` сохранён отдельно). `hit_test` пропускает узлы с `effective_locked == true`.
  - В `rust/crates/kadra_core/src/api.rs` `SceneNodeBounds` расширен полем `effective_locked: bool`; перегенерированы FFI-биндинги через `flutter_rust_bridge_codegen v2.13.0`.
  - Вычисляемое поле `effective_locked` **не сериализуется** в JSON документа.
- **Dart Engine (`packages/kadra_engine`):**
  - `EngineNodeBounds` расширен полем `effectiveLocked` и вычисляемым свойством `isLockedByAncestor` (`effectiveLocked && !isLocked`).
  - `NativeDocumentSession`, `NativeRenderSession`, `FakeDocumentSession` и `FakeRenderSession` передают/вычисляют `effectiveLocked` с защитой от циклов.
- **Flutter UI (`app`):**
  - `SceneSnapshot.isNodeEffectivelyLocked` / `isNodeLockedByAncestor` и `CanvasEditorController.isNodeEffectivelyLocked` / `hasUnlockedSelection` / `isSelectionEffectivelyLocked` обеспечивают единую семантику для всего редактора.
  - `CanvasInteractionController` исключает эффективно заблокированные узлы из click hit-testing, marquee selection, `hitTestHandle`, move/resize/rotate; при блокировке уже выделенного или перетаскиваемого объекта `refreshBounds()` и `toggleNodeLock()` безопасно отменяют активный жест и отключают интерактивные ручки гизмо (`CanvasOverlayPainter.isSelectionLocked`).
  - `LayerRowItem` отображает отдельный индикатор унаследованной блокировки (`layer-inherited-lock-<id>`) без изменения собственного `node.isLocked`, позволяя выбрать заблокированный объект и разблокировать родителя с сохранением собственной блокировки дочернего узла.
  - `TransformSection` и `AlignmentSection` отображают бейдж `Locked by Group` / `Locked` и блокируют поля геометрии (`X`, `Y`, `W`, `H`, `Rotate`) и кнопки выравнивания.

---

## 2. Дефект №2 — Deterministic Hierarchical Layer Ordering

### Причина возникновения
`DocumentOp::ReorderNode` переставлял элемент только внутри вектора `scene.nodes`, не учитывая ключи сортировки `(track_z_index, track_idx, node.z_index, node_idx)`, иерархию `parent_id` и массив `GroupNode.children_ids`. В результате визуальный порядок в `LayerTreePanel`, порядок растеризации в `CpuBackend` и порядок выбора в `hit_test` расходились при разных `z_index` или наличии групп. Дополнительно в `LayerTreePanel` обработчик `Listener.onPointerMove` был локализован на отдельной строке и выставлял `_targetDisplayIndex = index` исходной строки.

### Внесённые исправления
- **Единый канонический порядок композиции (`rust/crates/kadra_doc/src/scene.rs`):**
  - Введены методы `track_sort_key`, `ordered_root_indices`, `ordered_root_indices_for_track`, `ordered_children_indices` и `composition_order_indices` (bottom-to-top иерархический обход с защитой от циклов: корневые узлы сортируются по `(track_z_index, track_idx, z_index, node_idx)`, дочерние узлы внутри группы — по `(z_index, position_in_children_ids, node_idx)`).
  - `prepare_scene`, `hit_test`, `compute_scene_node_bounds` и `SceneSnapshot.buildLayerTreeEntries()` (обратный порядок top-to-bottom с вложенной глубиной `depth`) используют **идентичный** канонический порядок.
- **Обратимый scoped `ReorderNode` (`rust/crates/kadra_doc/src/op.rs`, `processor.rs`):**
  - `DocumentOp::ReorderNode` расширен обратно-совместимыми опциональными полями (`#[serde(default, skip_serializing_if = ...)]`): `to_sibling_index`, `validate_parent`, `target_parent_id`, `validate_track`, `target_track_id`, `new_z_index`, `old_z_index`, `new_children_ids`.
  - Валидация запрещает перенос между разными группами или разными треками (`OpError::InvalidOperation`), сохраняя целостность `parent_id` и `track_id`.
  - Автоматически вычисляется согласованный `z_index` между соседями и синхронизируется `GroupNode.children_ids`.
  - Инверсная операция точно восстанавливает исходную позицию в `scene.nodes`, исходный `z_index` и исходный `children_ids`.
  - Холостые перестановки (без изменения порядка) подавляются и не создают записей Undo; неудачный drop не изменяет документ.
- **UI Drag-and-Drop (`app/lib/src/canvas/panels/layer_tree_panel.dart`):**
  - Переписан на глобальный hit-testing строк через `GlobalKey` с порогом начала перетаскивания (`4 px`), проверкой допустимости целевой группы/трека (`_canDropOnto`) и вызовом `CanvasEditorController.reorderNodeInScope(...)`.

---

## 3. Дефект №3 — Font Asset Identity Synchronization

### Причина возникновения
1. `TypographyInspectorSection` вызывал `_updateStyle(style.copyWith(fontFamily: family))`, оставляя устаревший `font_asset_id`.
2. `TextNodeSnapshot.copyWith` использовал `fontAssetId: fontAssetId ?? this.fontAssetId`, делая невозможной явную очистку `fontAssetId` до `null` при переключении на встроенный шрифт.
3. Инспектор подмешивал захардкоженные семейства (`Inter`, `Roboto`) и фиктивные веса `[400, 500, 600, 700]` вне зависимости от реально загруженных шрифтов.
4. `hit_test` и `compute_scene_node_bounds` не получали `FontManager` активной `RenderSession`.

### Внесённые исправления
- **Rust (`font_manager.rs`, `cpu.rs`, `hit_test.rs`, `api.rs`):**
  - В `FontManager` разделены хранилища `fonts_by_id` (проектные и встроенные идентификаторы) и `faces_by_hash` (дедупликация байтов), добавлена функция `resolve_font(font_asset_id, requested_family, requested_weight) -> ResolvedFont` с приоритетом `font_asset_id` и безопасным fallback при отсутствующем ассете (`asset_missing: true`).
  - `list_loaded_fonts()` возвращает детерминированный список с дедупликацией по `(sha256_hash, weight, style)` и приоритетом проектных записей.
  - `CpuBackend` (`DrawText`), `hit_test_with_fonts`, `compute_scene_node_bounds_with_fonts` и `RenderSession` используют `FontManager::resolve_font` для точного шейпинга и расчёта границ.
- **Dart & Flutter (`canvas_document_models.dart`, `typography_inspector_section.dart`, `canvas_interaction_controller.dart`):**
  - В `TextNodeSnapshot.copyWith` внедрён sentinel `const Object _unset = Object()`, позволяющий строго различать непереданный аргумент, новое значение и явный `null`.
  - `TypographyInspectorSection` строит список шрифтов и доступных начертаний строго из `CanvasEditorController.availableFonts` (`EngineLoadedFont`):
    - для проектного шрифта атомарно обновляет `(fontFamily, fontWeight, fontAssetId: font.id)`;
    - для встроенного шрифта атомарно обновляет `(fontFamily, fontWeight, fontAssetId: null)`;
    - отображает только реально доступные веса выбранного шрифта;
    - никогда не удаляет шрифт из `AssetStore` при смене выбора.
  - Одна смена шрифта записывается как ровно **одна** операция `UpdateTextStyle` (1 Undo) с немедленной синхронизацией `RenderSession` и пересчётом границ (`CanvasViewport` + `CanvasInteractionController.refreshBounds()`).

---

## 4. Дефект №4 — AppSlider Gesture Transactions & Async Consistency

### Причина возникновения
`AppSlider` предоставлял только `onChanged`, из-за чего непрерывное перетаскивание любого ползунка (`LayerTreePanel`, `TransformSection`, `ShapeInspectorSection`, `TypographyInspectorSection`) генерировало десятки отдельных записей Undo. Дополнительно асинхронные FFI-вызовы `beginGesture` / `updateGesture` / `commitGesture` не были строго сериализованы в единой очереди с защитой от гонок, потери последнего значения и конфликта между панелями.

### Внесённые исправления
- **Дизайн-система (`packages/kadra_design/lib/src/widgets/app_slider.dart`):**
  - Расширен обратно-совместимым API жизненного цикла: `onChangeStart`, `onChanged`, `onChangeEnd`, `onChangeCancel`.
  - Поддержаны мышь, touch, клавиатура (`Arrow`, `PageUp/Down`, `Home/End`, `Escape`), accessibility (`Semantics.onIncrease/onDecrease`), системная отмена указателя (`Listener.onPointerCancel` + `onHorizontalDragCancel`) и безопасная отмена при `dispose()` или отключении виджета.
  - Переход с `onTapDown` на `onTapUp` исключил двойную транзакцию перед началом горизонтального драга.
- **Rust (`rust/crates/kadra_doc/src/processor.rs`):**
  - `ActiveGesture` расширен поддержкой коалесценции `UpdateShapeStyle` и `UpdateTextStyle` (помимо `UpdateTransform`, `UpdateOpacity`, `UpdateText`).
- **Асинхронная очередь и согласованность (`CanvasEditorController` & `CanvasInteractionController`):**
  - Реализована строгая FIFO-очередь задач (`_pendingTasks` + `_drainQueue`, устойчивая к зонам Dart/Flutter `FakeAsync`) и генерационный счётчик `_gestureGeneration`.
  - Гарантированы порядок `beginGesture -> updateGesture -> commitGesture`, сохранение последнего значения перед коммитом (коалесценция промежуточных шагов), отбрасывание отложенных обновлений после отмены, монотонная защита от устаревших кадров (`_renderFrameSeq`), запрет одновременных конфликтующих жестов из разных панелей (`owner`), восстановление состояния после ошибок FFI и автоотмена при закрытии панели, смене выделения или `dispose()`.
  - Все 9 документных ползунков редактора подключены к транзакционному API (`layers-opacity-slider`, `transform-opacity-slider`, `shape-corner-radius-slider`, `shape-polygon-sides-slider`, `shape-star-points-slider`, `shape-stroke-width-slider`, `typography-font-size-slider`, `typography-line-height-slider`, `typography-letter-spacing-slider`). Настроечные ползунки приложения (`DeveloperShowcaseSection`) намеренно не используют документные транзакции.
- **Сопутствующее исправление FFI (`packages/kadra_engine`):**
  - В `NativeRenderGateway._ensureInit` и `NativeEngineGateway.create` добавлена проверка `RustLib.instance.initialized`, устраняющая исключение `Should not initialize flutter_rust_bridge twice` при одновременном использовании `DocumentSession` и `RenderSession` на Linux.

---

## 5. Архитектурные решения
Контракт единого иерархического порядка композиции, вычисляемой эффективной блокировки, идентификации шрифтов и сериализованных транзакций жестов зафиксирован в **`DECISIONS.md` (ADR-0010)**.

---

## 6. Регрессионное тестирование
- **Rust (`rust/crates/kadra_render/tests/p4_05_stabilization_tests.rs`):** 21 новый тест (дефекты 1–4, включая проверку реальных пикселей RGBA8, hit-testing, сериализации и `children_ids`). Всего в Rust workspace: **155 тестов** (было 134).
- **Flutter WidgetTester (`app/test/p4_05_stabilization_test.dart`):** 21 комплексный тест, покрывающий все 24 сценария реального UI-взаимодействия (canvas move/marquee/resize, inspector lock, LayerTreePanel D&D, Typography font/weight popovers, реальный drag всех ползунков, cancel, zero-delta, keyboard, panel close, rapid sequential edits, cross-panel conflict rejection, dispose).
- **Design System (`packages/kadra_design/test/form_and_overlay_test.dart`):** 2 новых теста жизненного цикла `AppSlider`.
- **Нативный Linux FFI end-to-end (`packages/kadra_engine/test/p4_05_native_integration_test.dart`):** 4 сквозных теста через настоящий `NativeEngineGateway` (`DocumentSession` + `RenderSession` + `libkadra_core.so`).
- Всего в Flutter/Dart workspace: **239 тестов** (было 212).

---

## 7. Оставшиеся ограничения
1. Перенос узла между разными родительскими группами или треками через drag-and-drop (reparenting) намеренно запрещён в рамках P4-05 и может быть вынесен в отдельный UX-контракт позже (`SetParentNode`).
2. Интерактивный ручной прогон всех кликов в живом GUI-окне не автоматизировался; вместо этого подтверждён запуск собранного Linux-бинарника `kadra_app` в среде `DISPLAY=:0` / `WAYLAND_DISPLAY=wayland-1` с Impeller OpenGLESSDF без ошибок, а сквозная логика проверена через реальный нативный FFI (`p4_05_native_integration_test.dart`) и `WidgetTester`.
3. На платформе Web рендеринг по-прежнему работает через `WebEngineGateway` (без WASM-компиляции `kadra_core`, запланированной на более поздние фазы).
