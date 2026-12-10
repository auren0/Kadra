# Статус разработки (`DEVELOPMENT_STATUS.md`)

Актуальный срез состояния репозитория **Kadra** (`/home/auren/Projects/kadra`) по итогам выполнения задачи **P4-05 (Layer Tree Panel & Context Inspector)**. Фазы P0, P1, P2 и P3 полностью завершены, в фазе P4 успешно выполнены задачи P4-01, P4-02, P4-03, P4-04 и P4-05.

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

8. **Тестирование и документация**:
   - Созданы 9 тестов дерева слоёв в `app/test/layer_tree_panel_test.dart`.
   - Созданы 8 тестов контекстного инспектора в `app/test/context_inspector_test.dart`.
   - Добавлен тест 14 в `packages/kadra_engine/test/document_session_test.dart`.
   - Создана техническая документация [`docs/LAYER_TREE_AND_INSPECTOR.md`](file:///home/auren/Projects/kadra/docs/LAYER_TREE_AND_INSPECTOR.md).
   - Обновлен [`ROADMAP.md`](file:///home/auren/Projects/kadra/ROADMAP.md).

---

## Что проверено

1. **Rust Workspace:**
   - `cargo fmt --all -- --check` — **УСПЕШНО** (0 расхождений).
   - `cargo check --workspace` — **УСПЕШНО** (0 ошибок, 0 предупреждений).
   - `cargo clippy --workspace --all-targets -- -D warnings` — **УСПЕШНО** (0 замечаний).
   - `cargo test --workspace` — **УСПЕШНО** (все **134 теста** пройдены).
   - `cargo build --release` — **УСПЕШНО** (сгенерирована актуальная `libkadra_core.so`).

2. **Dart / Flutter Workspace:**
   - `dart format --output=none --set-exit-if-changed app/lib app/test packages` — **УСПЕШНО** (0 расхождений).
   - `flutter analyze` — **УСПЕШНО** (0 ошибок, 0 предупреждений, 0 хинтов).
   - `flutter test app/test packages/kadra_design/test packages/kadra_engine/test` — **УСПЕШНО** (все **212 тестов** пройдены).
   - `flutter build linux --no-pub` — **УСПЕШНО** (`build/linux/x64/release/bundle/kadra_app`).
   - `flutter build web --no-pub` — **УСПЕШНО** (`build/web`).

3. **Архитектурные инварианты (AGENTS.md):**
   - Строгий запрет Material 3 и Cupertino соблюдён на 100%.
   - Иконки исключительно из Fluent UI System Icons через `AppIcons`.
   - Типографика и шрифты через `AppTheme.of(context).typography`.
   - Единственный источник истины — `EngineDocumentSession`.
