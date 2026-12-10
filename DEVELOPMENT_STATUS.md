# Статус разработки (`DEVELOPMENT_STATUS.md`)

Актуальный срез состояния репозитория **Kadra** (`/home/auren/Projects/Kadra`) по итогам выполнения **P4-05**, **P4-05a/b/c** и **P4-06 Part 1 (Multi-Page Scene Operations & Active Scene Routing)** (остались Part 2 — лента страниц UI и Part 3 — JSON-шаблоны).

---

## Что реализовано

1. **Операции документа и ядро (`kadra_doc` & `kadra_core`)**:
   - Реализовано 7 новых гранулярных обратимых операций в `rust/crates/kadra_doc/src/op.rs`:
     - `UpdateVisibility { scene_id, node_id, is_visible, old_is_visible }`
     - `UpdateLock { scene_id, node_id, is_locked, old_is_locked }`
     - `UpdateBlendMode { scene_id, node_id, blend_mode, old_blend_mode }`
     - `UpdateNodeName { scene_id, node_id, new_name, old_name }`
     - `UpdateShapeStyle { scene_id, node_id, new_shape, old_shape }`
     - `UpdateTextStyle { scene_id, node_id, new_style, old_style }`
     - `UpdateMediaFit { scene_id, node_id, new_fit, old_fit }`
     - `ReorderNode { scene_id, node_id, from_index, to_index }`
   - Полная интеграция в `CommandProcessor`, поддержка атомарности в `DocumentOp::Batch`, строгое сохранение $O(1)$ по памяти при Undo/Redo.
   - Добавлено 8 интеграционных тестов (тесты 17–24) в `rust/crates/kadra_doc/tests/command_processor_tests.rs`.

2. **Иконки дизайн-системы (`packages/kadra_design`)**:
   - В `packages/kadra_design/lib/src/icons/app_icons.dart` добавлены 11 проверенных глифов Fluent UI System Icons со всеми 4 вариантами (`regular20`, `filled20`, `regular24`, `filled24`):
     - `chevronUp`
     - `alignLeft`, `alignCenterHorizontal`, `alignRight`, `alignTop`, `alignCenterVertical`, `alignBottom`
     - `textAlignLeft`, `textAlignCenter`, `textAlignRight`, `textAlignJustify`
   - Все 11 тестов дизайн-системы пройдены без нарушений.

3. **Чистый Dart Engine (`packages/kadra_engine`)**:
   - Расширен `DocumentOp` новыми типами операций с factory-конструкторами и сериализацией.
   - Реализована симуляция мутаций для всех новых операций в `FakeDocumentSession`.
   - Добавлен интеграционный тест Native Rust FFI в `document_session_test.dart`.

4. **Координатор состояния и модели данных (`app/lib/src/canvas/`)**:
   - `CanvasDocumentModels`: Неизменяемые модели `DocumentSnapshot`, `SceneSnapshot`, `NodeSnapshot`, `TransformSnapshot`, `ShapeNodeSnapshot`, `TextNodeSnapshot`, `ImageNodeSnapshot`, `VideoNodeSnapshot`, `GroupNodeSnapshot`, `ColorRgbaSnapshot`, `BlendModeEnum`, `TextAlignmentEnum`, `MediaFitEnum`.
   - `CanvasEditorController`: Единый координирующий `ChangeNotifier` редактора:
     - Обеспечивает `EngineDocumentSession` как единственный источник истины.
     - Синхронизирует `CanvasSelectionModel` между холстом, деревом слоёв и инспектором.
     - Предоставляет методы непрерывных жестов `beginOpacityGesture` / `updateOpacityGesture` / `commitGesture` (ровно 1 запись Undo на непрерывное перемещение ползунка).
     - Выполняет расчет геометрического выравнивания `alignSelection` (относительно холста или габаритного контейнера выделения) с атомарной записью пачки операций.

5. **Панель дерева слоёв (`LayerTreePanel`)**:
   - `app/lib/src/canvas/panels/layer_tree_panel.dart` и `layer_row_item.dart`.
   - Отображение слоёв в реальном визуальном порядке композиции: верхний слой композиции (`scene.nodes.last`) находится вверху панели (строка 0).
   - Индикаторы типов узлов (текст, фигура, изображение, видео, группа).
   - Кнопки переключения видимости (`isVisible`) и блокировки (`isLocked`) через `DocumentOp` с поддержкой Undo/Redo.
   - Заблокированные слои невозможно переместить или трансформировать гизмо на холсте.
   - Drag-and-drop изменение порядка слоёв с индикатором вставки и генерацией ровно одной записи Undo.
   - Панель быстрого управления: ползунок прозрачности (`0–100%`) и всплывающее меню режимов наложения (`BlendModeEnum`).

6. **Контекстно-зависимый инспектор (`ContextInspector`)**:
   - `app/lib/src/canvas/inspector/context_inspector.dart`.
   - **Пустое выделение**: `CanvasPropertiesSection` с размерами холста, соотношением сторон, цветом фона и метаданными страницы.
   - **Одиночная фигура**: `TransformSection` (X/Y/W/H/Rotation/Opacity/Blend Mode), `AlignmentSection` и `ShapeInspectorSection` (тип фигуры, скругление углов, палитра с Hex-кодом, переключатель обводки с цветом и толщиной).
   - **Одиночный текст**: `TypographyInspectorSection` (шрифты сессии, размер, вес, 4 кнопки выравнивания текста, line-height, letter-spacing, цвет текста).
   - **Одиночное медиа**: `MediaInspectorSection` (ID ассета, режимы подгонки contain/cover/fill/none).
   - **Одиночная группа**: Сводка состава группы и количества дочерних элементов.
   - **Множественное выделение**: Сводка выделения и панель выравнивания `AlignmentSection` с переключателем режима (относительно холста / относительно выделения).

7. **Адаптивный интерфейс (`CanvasViewportScreen`)**:
   - На экранах $\ge 960$ px: полноценный 3-панельный макет (Слева: `LayerTreePanel` 260 px, Центр: `CanvasViewport`, Справа: `ContextInspector` 290 px) с 1px разделителями.
   - На компактных экранах ($< 960$ px): `CanvasViewport` занимает весь экран, а панели слоёв и инспектора открываются в виде всплывающих боковых панелей (drawers) без layout overflow.
   - Кнопки переключения панелей и Undo/Redo интегрированы в верхний тулбар.

8. **Стабилизация P4-05 (4 исправления аудита + асинхронная согласованность):**
   - **Hierarchical Lock Propagation:** вычисляемый `effective_locked` (цикл-безопасный обход предков, не сериализуется в JSON, не влияет на рендер пикселей) в `kadra_render`, `kadra_core` FFI (`SceneNodeBounds.effective_locked`), `kadra_engine` (`EngineNodeBounds`) и UI (`CanvasInteractionController`, `CanvasOverlayPainter`, `LayerRowItem`, `TransformSection`, `AlignmentSection`).
   - **Deterministic Hierarchical Layer Ordering:** единый канонический порядок `Scene::composition_order_indices()` для рендерера, hit-testing и `LayerTreePanel`; обратно-совместимое расширение `ReorderNode` с проверкой группы/трека, пересчётом `z_index`, синхронизацией `GroupNode.children_ids` и подавлением пустых Undo-записей; реальный cross-row drag-and-drop в `LayerTreePanel`.
   - **Font Asset Identity Synchronization:** `FontManager::resolve_font` с приоритетом `font_asset_id`, проброс `FontManager` в `RenderSession` hit-test/bounds, sentinel-based `TextNodeSnapshot.copyWith` для явной очистки `fontAssetId: null`, атомарное обновление `(fontFamily, fontWeight, fontAssetId)` в `TypographyInspectorSection` только по реально загруженным шрифтам/весам.
   - **AppSlider Gesture Transactions & Async Consistency:** расширение `AppSlider` (`onChangeStart`, `onChanged`, `onChangeEnd`, `onChangeCancel`, pointer-cancel, Escape, keyboard, dispose), поддержка `UpdateShapeStyle` и `UpdateTextStyle` в `ActiveGesture`, подключение всех 9 документных ползунков редактора, зонально-безопасная FIFO-очередь в `CanvasEditorController`/`CanvasInteractionController` с защитой от гонок и конфликтов панелей, а также исправление двойной инициализации `RustLib` в `NativeRenderGateway`.

9. **Тестирование и документация:**
   - Rust: добавлен 21 регрессионный тест в `rust/crates/kadra_render/tests/p4_05_stabilization_tests.rs`.
   - Flutter/Dart: добавлен 21 комплексный `WidgetTester`-тест в `app/test/p4_05_stabilization_test.dart`, 2 теста жизненного цикла `AppSlider` в `packages/kadra_design/test/form_and_overlay_test.dart` и 4 сквозных нативных Linux FFI теста через настоящий `NativeEngineGateway` в `packages/kadra_engine/test/p4_05_native_integration_test.dart`.
   - Создана документация [`docs/P4_05_STABILIZATION.md`](file:///home/auren/Projects/Kadra/docs/P4_05_STABILIZATION.md), добавлен `ADR-0010` в [`DECISIONS.md`](file:///home/auren/Projects/Kadra/DECISIONS.md), обновлены `docs/LAYER_TREE_AND_INSPECTOR.md`, `docs/CANVAS_INTERACTION.md`, `docs/TEXT_RENDERING.md`, `docs/DOCUMENT_SCHEMA.md` и [`ROADMAP.md`](file:///home/auren/Projects/Kadra/ROADMAP.md).

10. **P4-05a — Постоянное хранилище проектов (`kadra_storage` SQLite WAL), автосохранение и Web-уведомление:**
   - В `rust/crates/kadra_core/src/api.rs` добавлен `ProjectStorageSession` и `FfiProjectMeta` (`open`, `open_in_memory`, `create_project`, `list_projects`, `get_project_meta`, `load_project_json`, `save_project_json`, `delete_project`, `close`) поверх `kadra_storage::ProjectStore` с перегенерацией FRB-биндингов.
   - В `packages/kadra_engine` добавлены `ProjectStorageGateway`, `StoredProjectMeta`, `NativeProjectStorageGateway` и проброс `storageDir` через `bootstrapEngineGateway` и `NativeEngineGateway`.
   - В `app` реализованы `NativeStorageProjectRepository`, `ProjectAutoSaver` (debounced неблокирующее автосохранение, flush при закрытии проекта и через `AppLifecycleListener`, видимый баннер ошибок с Retry без порчи предыдущего снапшота), путь хранения `defaultProjectStorageDir()` (`$XDG_DATA_HOME/kadra/storage` / `~/.local/share/kadra/storage` на Linux) и предупреждение о несохраняемом in-memory хранилище на Web.
   - Добавлены тесты во временных папках: 3 нативных Linux FFI теста (`packages/kadra_engine/test/project_storage_native_test.dart`) и 5 unit/widget-тестов (`app/test/project_persistence_test.dart`).
11. **P4-05b — Добавление и удаление объектов на холсте (`AddNode` / `RemoveNode`):**
   - Использованы существующие операции `DocumentOp::AddNode` / `RemoveNode` / `Batch` (сделаны опциональными `index` и `removedNode` в `RemoveNodeOp`, добавлена проверка `parent_id`-ограничения в `FakeDocumentSession`).
   - В `CanvasEditorController` добавлены `addRectangle`, `addEllipse`, `addText` (размещение в центре видимой области `CanvasViewportController.visibleCenterInCanvas`, авто-выделение) и `deleteSelection` (блокировка удаления эффективно заблокированных узлов, каскадное удаление детей группы в 1 `Batch` = 1 Undo с восстановлением порядка слоёв и детей).
   - В `CanvasViewportScreen` добавлена панель инструментов (`Rectangle`, `Ellipse`, `Text`, `Delete`) только на `kadra_design` + `AppIcons`, обработка клавиш `Delete`/`Backspace` с защитой при вводе в `EditableText`, и исправлен overflow заголовков в `ShapeInspectorSection`, `TypographyInspectorSection` и `TransformSection`.
   - Добавлены тесты: 3 `WidgetTester`-сценария в `app/test/canvas_add_delete_test.dart` и 1 сквозной нативный Linux FFI тест в `packages/kadra_engine/test/canvas_add_delete_native_test.dart`.
12. **P4-05c — Реальный рендер PNG/JPEG, вставка картинок и авто-восстановление картинок/шрифтов:**
   - В `rust/crates/kadra_render` добавлен `ImageCache` (`image = 0.25.10`, MIT/Apache-2.0, `png`+`jpeg`, лимиты 8192px / 32MP / 64MB, одноразовое декодирование и кэширование premultiplied `Pixmap` + кэширование ошибок), реальный `CpuBackend::DrawImage` с `MediaFit` (`Fill`/`Contain`/`Cover`/`None` с `Mask`-клиппингом), трансформациями, прозрачностью, blend modes и заметной заглушкой для битых/отсутствующих файлов; `FontManager::sync_project_fonts` устойчив к битым шрифтам.
   - В `kadra_doc` добавлены обратимые операции `RegisterAsset` / `UnregisterAsset`; в `kadra_core` FFI и `kadra_engine` добавлены `syncProjectImages`, `loadImageFromStore`, `DocumentOp.registerAsset`; исправлены двойная инициализация `RustLib` в `NativeAssetGateway`, singleton-dispose `NativeRenderGateway` в `NativeEngineGateway` и `PlatformInt64.toInt()` для Web.
   - В `app` добавлены автосинхронизация шрифтов и картинок при открытии проекта, `CanvasEditorController.addImageFromAsset` (пропорции, 1 `Batch` = 1 Undo) и диалог `InsertImageDialog` (с импортом в `AssetStore` и честным предупреждением об ограничении на Web).
   - Добавлены тесты: 3 real-pixel Rust теста (`image_rendering_tests.rs`), 1 сквозной Linux FFI тест (`image_render_native_test.dart`) и 2 widget-теста (`canvas_image_insert_test.dart`).
13. **P4-06 (Часть 1 из 3) — Операции со страницами (сценами) без интерфейса:**
   - В `kadra_doc` (`op.rs`, `processor.rs`) добавлены обратимые операции `AddScene`, `DuplicateScene` (с перегенерацией `NodeId`/`TrackId`, сохранением иерархии групп, порядка слоёв и ссылок на ассеты), `RemoveScene` (с запретом удаления последней страницы) и `ReorderScene` (с подавлением пустых Undo); добавлен `OpError::SceneAlreadyExists`.
   - В `kadra_engine` добавлены `AddSceneOp`, `DuplicateSceneOp`, `RemoveSceneOp`, `ReorderSceneOp` и их поддержка в `FakeDocumentSession` (FFI-методы `DocumentSession` и `RenderSession` уже поддерживали `scene_id`).
   - В `app` добавлены `activeSceneId` / `setActiveScene` (без записи в Undo) и методы страниц в `CanvasEditorController`, обновление `sceneId` и границ при смене сцены в `CanvasInteractionController`/`CanvasViewport`, а также проброс `sceneId: ctrl.activeSceneId` из `CanvasViewportScreen`.
   - Добавлены тесты: 4 Rust теста (`rust/crates/kadra_doc/tests/scene_ops_tests.rs`), 1 сквозной нативный Linux FFI тест (`packages/kadra_engine/test/multi_page_scenes_native_test.dart`) и 2 теста контроллера/вьюпорта (`app/test/multi_page_controller_test.dart`).

---

## Что проверено

1. **Rust Workspace:**
   - `cargo fmt --all -- --check` — **УСПЕШНО** (0 расхождений).
   - `cargo check --workspace` — **УСПЕШНО** (0 ошибок, 0 предупреждений).
   - `cargo clippy --workspace --all-targets -- -D warnings` — **УСПЕШНО** (0 замечаний).
   - `cargo test --workspace` — **УСПЕШНО** (все **162 теста** пройдены).
   - `cargo build --release -p kadra_core` — **УСПЕШНО** (`libkadra_core.so`, FRB codegen `v2.13.0`).

2. **Dart / Flutter Workspace:**
   - `dart format --output=none --set-exit-if-changed app/lib app/test packages` — **УСПЕШНО** (145 файлов, 0 расхождений).
   - `flutter analyze` — **УСПЕШНО** (0 ошибок, 0 предупреждений, 0 хинтов).
   - `flutter test app/test packages/kadra_design/test packages/kadra_engine/test` — **УСПЕШНО** (все **257 тестов** пройдены, включая `multi_page_scenes_native_test.dart` и `multi_page_controller_test.dart`).
   - `flutter build linux --no-pub` — **УСПЕШНО** (`app/build/linux/x64/release/bundle/kadra_app`).
   - `flutter build web --no-pub` — **УСПЕШНО** (`app/build/web`).
   - **Smoke-запуск Linux-бинарника:** подтверждён чистый старт `kadra_app` в среде `DISPLAY=:0` / `WAYLAND_DISPLAY=wayland-1` (Impeller OpenGLESSDF) без исключений и падений.

3. **Архитектурные инварианты (AGENTS.md):**
   - Строгий запрет Material 3 и Cupertino соблюдён на 100%.
   - Иконки исключительно из Fluent UI System Icons через `AppIcons`.
   - Типографика и шрифты через `AppTheme.of(context).typography`.
   - Единственный источник истины — `EngineDocumentSession`.
