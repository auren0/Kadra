# Development Roadmap & AI-Agent Task Breakdown (`ROADMAP.md`)

Development is organized into 10 sequential phases (**P0 – P9**). Every phase is broken down into small, isolated tasks designed so an AI agent can complete and verify **one task per iteration** without touching unrelated modules.

---

## Phase P0 — Architecture, Design System Foundation & App Shell (COMPLETED)

- [x] **P0-01**: Verify toolchain, package compatibility, and license compliance (`docs/THIRD_PARTY_LICENSES.md`).
- [x] **P0-02**: Configure Dart Pub Workspace monorepo (`pubspec.yaml`, `app/`, `packages/kadra_design`, `packages/kadra_engine`).
- [x] **P0-03**: Implement custom design tokens (`AppPalette`, `AppColors` light/dark, `AppSpacing`, `AppRadii`, `AppMotion`, `AppDensity`, `AppElevation`).
- [x] **P0-04**: Implement centralized Microsoft Fluent UI System Icons (`AppIconGlyph`, `AppIcons` with 47 verified Regular & Filled icons at 20/24 px, `AppIcon`).
- [x] **P0-05**: Implement `FontRegistry` (`assets/fonts/` readiness + runtime `FontLoader`) and `AppTypography`.
- [x] **P0-06**: Implement `AppTheme`, `AppThemeScope`, `AppBreakpoints`, `AdaptiveLayout`, `AppPressable`, `AppButton`, `AppIconButton`, and `AppSurface`.
- [x] **P0-07**: Implement `kadra_engine` contract (`EngineGateway`, `EngineInfo`, `EngineCapability`, `CancellableJob`, `CancellationToken`, `FakeEngineGateway`).
- [x] **P0-08**: Implement Material-free `KadraApp` (`WidgetsApp`), `HomeShell` adaptive navigation, and cross-platform `Shortcuts`/`Actions` (`Ctrl`/`⌘`).
- [x] **P0-09**: Author `ARCHITECTURE.md`, `DECISIONS.md`, `ROADMAP.md`, `AGENTS.md`, and `DEVELOPMENT_STATUS.md`.

---

## Phase P1 — Rust Workspace & `flutter_rust_bridge` Integration

> **Prerequisite:** Install the Rust toolchain (`rustup`, `cargo`, `rustc >= 1.85`) and `flutter_rust_bridge_codegen` (`2.13.0`) on the build machine.

- [x] **P1-01: Initialize Cargo Workspace & `kadra_core` Crate**
  - **Scope:** Create `rust/Cargo.toml` and `rust/crates/kadra_core/{Cargo.toml,src/lib.rs}` exposing `engine_info()`, `ping()`, and a cooperative cancellation token (`CancellationToken`).
  - **Status:** Created `rust/Cargo.toml` and `rust/crates/kadra_core`. Unit tests implemented in `lib.rs`. Rust toolchain installation is pending in host environment.
- [x] **P1-02: Configure `flutter_rust_bridge` Codegen (`v2.13.0`)**
  - **Scope:** Add `flutter_rust_bridge.yaml`, generate Dart/Rust glue into `packages/kadra_engine/lib/src/frb_generated/`, and verify zero warnings in `flutter analyze`.
  - **Status:** Сгенерированы Dart/Rust биндинги через `flutter_rust_bridge_codegen 2.13.0`. Созданы платформенные адаптеры `NativeEngineGateway` и `WebEngineGateway` без вызова нативного FFI в Web. Сборка Web и Linux успешно проверена.
- [x] **P1-03: Implement `RustEngineGateway` in `packages/kadra_engine`**
  - **Scope:** Implement `EngineGateway` backed by FRB calls, mapping Rust async tasks and `StreamSink<JobProgress>` into `CancellableJob<T>`.
  - **Verify:** Integration test in `packages/kadra_engine/test/` testing progress streaming and mid-job cancellation.
  - **Status:** Реализован `NativeEngineGateway` (с алиасом `RustEngineGateway`) в `packages/kadra_engine` с поддержкой настоящей FFI-загрузки, вызова `ping()`, получения `info()`, запуска асинхронных задач `runSyntheticJob` / `simulateWork` с потоковой передачей прогресса через `StreamSink<TaskProgress>` и сквозной кооперативной отменой (`CancellationToken`). Написаны интеграционные тесты `native_engine_gateway_test.dart` (9 тестов FFI), 11 модульных тестов в Rust, 8 тестов в `jobs_test.dart`. Все 31 Dart-тест и 11 Rust-тестов пройдены успешно. Сборка Linux и Web подтверждена.
- [x] **P1-04: Wire Native Engine Bootstrap with Graceful Fallback in `app`**
  - **Scope:** Update `app/lib/main.dart` to initialize `RustEngineGateway` when native library loading succeeds, falling back to `FakeEngineGateway` in pure widget test environments.
  - **Verify:** Run release Linux bundle and widget test suite with mocked and real gateways.
  - **Status:** Реализован асинхронный bootstrap движка в `app` и `packages/kadra_engine` без блокировки первого кадра. Поддержаны состояния `initializing`, `ready`, `degraded`, `failed`. Реализована упаковка `libkadra_core.so` в `bundle/lib` Linux приложения через CMake и относительный резолвинг через `Platform.resolvedExecutable`. Добавлен fallback на `DegradedEngineGateway` при отсутствии библиотеки и поддержка Web без нативного FFI. Добавлены 6 модульных тестов bootstrap и 5 новых widget-тестов (всего 42 теста Flutter и 11 Rust). Сборка Linux и Web подтверждена. Phase P1 полностью завершена.

---

## Phase P2 — Unified Document Model, Undo/Redo & Local Persistence

- [x] **P2-01: Core Document Schema in `rust/crates/kadra_doc`**
  - **Scope:** Define `Project`, `CanvasSpec`, `Scene`, `Track`, `SceneNode` (`Image`, `VideoClip`, `Shape`, `Text`, `Group`), `Transform2D`, and `Animatable<T>` with integer microsecond timestamps (`TimeMicros`).
  - **Verify:** `cargo test -p kadra_doc` (serialization round-trips via `serde` + `serde_json`).
  - **Status:** Создан библиотечный крейт `kadra_doc` в Cargo workspace. Реализована единая модель документа (`Project`, `CanvasSpec`, `Scene`, `Track`, `SceneNode`, `Transform2D`, `Animatable<T>`, `TimeMicros`, `AssetEntry`). Добавлена строгая валидация (`Validate`), версионирование схемы (`schema_version = 1`), JSON-сериализация и десериализация без потери данных. Написаны 13 модульных тестов. Создана спецификация `docs/DOCUMENT_SCHEMA.md`. Пройдены все проверки `cargo fmt`, `cargo check`, `cargo test` (24 теста), `cargo clippy`.
- [x] **P2-02: Deterministic `DocumentOp` & Reversible Command Processor**
  - **Scope:** Implement atomic operations (`AddNode`, `RemoveNode`, `UpdateTransform`, `ReorderLayer`, `SetText`, `SplitClip`, `TrimClip`) returning inverse operations for O(1) Undo/Redo.
  - **Verify:** Property/unit tests verifying `apply(op)` followed by `apply(inverse)` restores identical document hash.
  - **Status:** Реализованы типизированные атомарные обратимые операции `DocumentOp` (добавление/удаление узлов, изменение трансформации, прозрачности, текста, порядка слоёв, треков, переименование сцен, привязка родителей, транзакции `Batch`). Реализован `CommandProcessor` с ограничением истории (`VecDeque`), ветвлением redo, пошаговой отменой/повтором и автоматическим откатом транзакций при сбоях. Написаны 14 интеграционных тестов. Пройдены все проверки `cargo check`, `cargo test` (38 тестов), `cargo clippy`.
- [x] **P2-03: Transaction Coalescing for Continuous Gestures**
  - **Scope:** Support `TransactionId` in `kadra_doc` so rapid drag/rotate/scrub updates coalesce into a single undoable step on gesture commit.
  - **Status:** Реализован жизненный цикл непрерывных жестов (`begin_gesture`, `update_gesture`, `commit_gesture`, `cancel_gesture`) в `CommandProcessor`. Поддерживается коалесценция 1000+ промежуточных обновлений трансформаций, прозрачности и текста в единую запись Undo. Обеспечена защита от конфликтующих параллельных жестов (`GestureInProgress`), сохранение целостности при ошибках, подавление пустых Undo-записей при отсутствии чистых изменений и восстановление исходного состояния при отмене жеста. Добавлены 16 интеграционных тестов (всего 30 тестов в `command_processor_tests` и 54 в Rust workspace).
- [x] **P2-04: SQLite WAL Project Store & Content-Addressed Asset Folder (`kadra_storage`)**
  - **Scope:** Implement local project storage using `rusqlite` in WAL mode (`project_meta`, `snapshots`, `op_log`, `assets` tables) and content-addressed asset import (`assets/<hash>.<ext>`).
  - **Verify:** `cargo test -p kadra_storage` including simulated crash recovery from uncommitted WAL operations.
  - **Status:** Реализован библиотечный крейт `kadra_storage` на базе SQLite в режиме WAL (`project_meta`, `snapshots`, `op_log`, `assets`, `project_assets`). Реализованы транзакционное создание и обновление проектов, версионирование снапшотов, аудит операций, контентно-адресуемый импорт ассетов с потоковым вычислением SHA-256 (буфер 64 КБ, константная память для многогигабайтных видео), дедупликация идентичных медиафайлов, двухуровневая защита от Path Traversal, атомарное сохранение через `.tmp` + rename, криптографическая проверка целостности `verify_asset_integrity`, защита связанных ассетов от удаления (`AssetInUse`) и очистка осиротевших временных файлов. Написаны 16 интеграционных тестов (всего 70 тестов в Rust workspace). Успешно пройдены все проверки `cargo fmt`, `cargo check`, `cargo test`, `cargo clippy`, `dart format`, `flutter analyze` и `flutter test`. Создана документация `docs/STORAGE.md`.
- [x] **P2-05: Expose Document & Undo/Redo API through `EngineGateway`**
  - **Scope:** Bridge `createProject`, `openProject`, `applyOp`, `undo`, `redo`, and `watchDocumentSnapshot` to `packages/kadra_engine` and connect `UndoIntent` / `RedoIntent` in `app`.
  - **Status:** Реализован FFI-мост между `kadra_doc` (`CommandProcessor`) и Flutter через `flutter_rust_bridge` v2.13.0 и контракт `DocumentGateway` в `packages/kadra_engine`. В Rust реализован потокобезопасный `DocumentSession` (`Arc<Mutex<Option<CommandProcessor>>>`) с изоляцией сессий документов, поддержкой создания пустых и демонстрационных проектов, загрузки из JSON, атомарного применения `DocumentOp`, пошагового Undo/Redo и коалесценции жестов. В Dart реализованы интерфейсы `DocumentGateway`, `EngineDocumentSession`, типизированный sealed-класс `DocumentOp` и нативная реализация `NativeDocumentSession`. Все варианты шлюза (`NativeEngineGateway`, `FakeEngineGateway`, `WebEngineGateway`, `DegradedEngineGateway`, `InitializingEngineGateway`) обновлены с сохранением обратной совместимости. Написаны 16 интеграционных и модульных тестов Dart ↔ Rust FFI и 4 теста в Rust (всего 74 теста Rust и 58 тестов Flutter). Фаза P2 полностью завершена.

---

## Phase P3 — Project Hub, Core Design Widgets & Settings

- [x] **P3-01: Core Form & Overlay Primitives in `packages/kadra_design`**
  - **Scope:** Build Material-free `AppTextField` (on `EditableText`), `AppSlider`, `AppToggle`, `AppTooltip`, `AppDialog`, `AppPopover`, and `AppSplitView` (resizable panels).
  - **Verify:** Widget tests in `packages/kadra_design/test/` covering keyboard focus, pointer drag, and light/dark rendering.
  - **Status:** Реализован полный набор базовых элементов форм и оверлеев без Material и Cupertino: `AppTextField` (на базе `EditableText`, с placeholder, валидацией, префиксами/суффиксами и IME), `AppSlider` (с drag/keyboard управлением, дискретными делениями, защитой от некорректных диапазонов и `Semantics`), `AppToggle` (с анимацией и семантикой переключателя), `AppTooltip` (на базе `OverlayPortal` с авто-позиционированием у границ экрана и защитой от утечек), `AppDialog` / `showAppDialog` (модальный диалог с захватом фокуса, закрытием по Escape/барьеру и адаптивной шириной), `AppPopover` (с `AppPopoverController`, адаптивным переворотом при нехватке места и модальным барьером) и `AppSplitView` (горизонтальное и вертикальное разделение, драг и клавиатурное изменение долей, минимальные размеры и отсутствие overflow). Добавлена интерактивная витрина компонентов в Home shell. Написаны 15 комплексных widget-тестов (всего 73 теста Flutter и 74 теста Rust пройдены). Создана документация `docs/DESIGN_SYSTEM_PRIMITIVES.md`. Сборки Linux и Web подтверждены.
- [x] **P3-02: Project Hub & "New Project" Preset Dialog**
  - **Scope:** Implement recent projects grid, crash recovery banner, and aspect-ratio presets (Instagram Post 1080×1080, Story/Reel 1080×1920, YouTube 1920×1080, Presentation 16:9, Custom).
  - **Status:** Реализован главный экран управления проектами `ProjectHubView` с адаптивной сеткой карточек `ProjectCard`, живым поиском по названию, пустым и ошибочным состояниями, а также баннером аварийного восстановления `CrashRecoveryBanner`. Реализован диалог `NewProjectDialog` с готовыми пресетами холста (Instagram Post 1080×1080, Story/Reel 1080×1920, YouTube 1920×1080, Presentation 16:9 1920×1080, Custom), валидацией положительных размеров и блокировкой создания при некорректных данных. Архитектура данных разделена на абстрактный `ProjectRepository` и `InMemoryProjectRepository` с явным документированием ограничений сессионного хранения. Временная витрина компонентов P3-01 перенесена в раздел настроек разработчика. Написаны 16 модульных и интеграционных widget-тестов (всего 89 тестов Flutter и 74 теста Rust пройдены). Создана спецификация `docs/PROJECT_HUB.md`. Сборки Linux и Web подтверждены.
- [x] **P3-03: Asset Library & Drag-and-Drop Import**
  - **Scope:** Integrate file picker (`file_selector`) and desktop/tablet drag-and-drop (`super_drag_and_drop`) into the project's content-addressed asset store.
  - **Status:** Реализована библиотека медиаресурсов `AssetLibraryView` без использования Material и Cupertino. Интегрирован выбор файлов через диалог ОС (`file_selector`) и мультиплатформенный drag-and-drop (`super_drag_and_drop` в `AssetDropZone` с подавлением дребезга, визуальным оверлеем и тестовыми хуками). В крейте `kadra_storage` реализован метод `import_media_file` с автоматической проверкой расширений и истинных сигнатур файлов (magic bytes для PNG, JPEG, GIF, WebP, BMP, MP4, MOV, MKV, WebM, AVI, MP3, WAV, FLAC, OGG, SVG, Font) с отклонением некорректных и замаскированных текстовых файлов. В крейте `kadra_core` экспортирован `AssetSession` через `flutter_rust_bridge` 2.13.0. В `packages/kadra_engine` реализован чистый Dart-контракт `AssetGateway`, `NativeAssetGateway`, `FakeAssetGateway` и поддержка в `WebEngineGateway`. В `app` реализованы карточки ассетов `AssetCard`, пустое состояние `AssetEmptyView`, фильтрация по категориям (All, Images, Videos, Audio), живой поиск и изолированный отчет о пакетном импорте `AssetBatchBanner`. Написаны 19 комплексных widget-тестов, 15 тестов шлюза в engine и 18 тестов хранилища в Rust (всего 77 тестов Rust и 123 теста Flutter пройдены). Создана документация `docs/ASSET_LIBRARY.md`. Сборки Linux и Web подтверждены.
- [x] **P3-04: Persistent User Preferences & Shortcut Customization UI**
  - **Scope:** Persist theme mode, UI density override, scratch disk location, and custom shortcut bindings locally.
  - **Status:** Реализован полнофункциональный раздел настроек `SettingsView` с локальным хранением пользовательских предпочтений в JSON без Material и Cupertino. Добавлена модель `UserPreferences` с версионированием схемы (`formatVersion = 1`), абстрактный контракт `PreferencesRepository`, потокобезопасный `FilePreferencesRepository` с атомарной записью (`.tmp` и `renameSync`), автоматическим бэкапом поврежденных файлов (`.corrupt.<timestamp>`) и `InMemoryPreferencesRepository` для тестов и Web. Реализована интерактивная настройка темы (`System`, `Light`, `Dark`) с динамической адаптацией через `AppThemeScope` без перезапуска приложения, выбор плотности интерфейса (`AppDensity`: `Comfortable` 44 px vs `Compact` 32 px), управление каталогом кэша и scratch disk с диагностической проверкой доступности и записи (`ScratchDiskService`), выбором через системный диалог `file_selector` и сбросом к значениям по умолчанию. Реализована система кастомизации горячих клавиш `AppShortcutRegistry` с интерактивным диалогом захвата комбинаций `ShortcutCaptureDialog`, проверкой конфликтов дубликатов, защитой от случайного ввода голых букв без модификаторов и возможностью сброса отдельных или всех горячих клавиш. Временная витрина компонентов P3-01 вынесена в отдельную вкладку Developer Showcase. Написан 21 комплексный widget- и I/O-тест в `app/test/settings_test.dart` (все 144 теста Flutter и 77 тестов Rust пройдены). Создана документация `docs/USER_PREFERENCES.md`. Сборки Linux и Web подтверждены. Фаза P3 полностью завершена.

---

## Phase P4 — 2D Design Canvas, Layers, Typography & Vector Tools (Canva Workflow)

- [x] **P4-01: CPU/GPU 2D Scene Renderer in `rust/crates/kadra_render`**
  - **Scope:** Render `Scene` nodes (solid fills, gradients, rounded rectangles, images, blend modes, drop shadows) to an RGBA buffer / `wgpu` target.
  - **Status:** Создан крейт `kadra_render` (`#![deny(unsafe_code)]`) и подключен к Cargo workspace. Реализован модульный конвейер 2D-рендеринга: оценка временных интервалов и ключевых кадров `Animatable<T>` (`eval.rs`), матричные 2D-аффинные преобразования (`Affine2D` в `geometry.rs`), подготовка графа сцены, иерархическое наследование трансформаций и перемножение непрозрачностей групп (`scene_graph.rs`), детерминированная сортировка слоев по алгоритму художника и промежуточный поток команд рисования `DrawCommand`. Реализован высокопроизводительный, детерминированный программный CPU backend на базе `tiny-skia` 0.12.0 с поддержкой прямоугольников, скругленных прямоугольников, эллипсов, многоугольников, звезд, заливок `ShapeFill::Solid`, обводок `ShapeStroke`, 12 режимов наложения `BlendMode` и альфа-композитинга. Создана абстракция `RenderBackend` и подготовлен интерфейс `NullGpuBackend` для будущей интеграции с аппаратным `wgpu`. Написаны 16 модульных и интеграционных тестов (всего 93 теста Rust и 144 теста Flutter пройдены). Создана спецификация `docs/RENDERER.md`. Лицензия `tiny-skia` (BSD-3-Clause) задокументирована в `docs/THIRD_PARTY_LICENSES.md`.
- [x] **P4-02: External Texture Bridge & Interactive Canvas Viewport in `app`**
  - **Scope:** Display rendered frames in Flutter with pan/zoom (`Matrix4` viewport controller) and pixel-snapped background grid.
  - **Status:** Подключен Rust CPU-рендерер `kadra_render` к Flutter через потокобезопасный `RenderSession` в `kadra_core` и `flutter_rust_bridge` 2.13.0. В `packages/kadra_engine` реализован типизированный контракт `RenderGateway` (`NativeRenderGateway`, `FakeRenderGateway`, `WebRenderGateway`), исключения `RenderException` и `RenderSessionClosedException`, и модель кадра `RenderFrame`. В `app/linux/runner/` реализован нативный Linux External Texture Bridge на базе `FlPixelBufferTexture` и `FlTextureRegistrar` с двойной буферизацией и C FFI (`kadra_texture_bridge_*`), отображающий кадры через `Texture(textureId: id)`. В `app` создан интерактивный холст `CanvasViewport` и камера `CanvasViewportController` на базе `Matrix4` с панорамированием, масштабированием относительно курсора, fit-to-screen, 100% reset и фоновой субпиксельной сеткой `PixelGridPainter`. Реализована бесшовная навигация между Project Hub и экраном редактора `CanvasViewportScreen`. Написаны 10 тестов шлюза в engine, 3 теста Rust сессии и 11 widget- и математических тестов в app (всего 96 тестов Rust и 165 тестов Flutter пройдены). Создана документация `docs/CANVAS_VIEWPORT.md`. Сборки Linux и Web подтверждены.
- [x] **P4-03: Selection Box, Transform Gizmos & Smart Snapping Guides**
  - **Scope:** Implement hit-testing in `kadra_doc`, multi-select marquee, resize/rotate handles, and center/edge alignment guides drawn via Flutter `CustomPainter`.
  - **Status:** Реализован полнофункциональный механизм выделения и интерактивной трансформации графических объектов на холсте. В `kadra_render` реализована инверсия аффинной матрицы 3x3 `Affine2D.inverse()`, утилиты `Rect` и подсистема hit-testing (`hit_test.rs`) с поддержкой порядка наложения слоев, иерархических групп, блокировок, видимости, геометрических фигур (прямоугольники, скругленные прямоугольники, эллипсы) и вычислением мировых границ `compute_scene_node_bounds`. В `kadra_core` и FFI экспортированы `SceneNodeBounds`, `hit_test` и `get_scene_node_bounds`. В `packages/kadra_engine` добавлены чистые Dart-модели `EngineNodeBounds` и методы сессий без Flutter-зависимостей. В `app` создана подсистема интерактивного холста: модель выделения `CanvasSelectionModel`, 8 постоянных по размеру ручек масштабирования и ручка поворота `TransformHandle` с системными курсорами мыши, движок умных направляющих `SmartSnappingComputer` (выравнивание по краям, центрам и границам холста с конвертацией порога в пиксели экрана и подавлением по Alt), оверлейный рендерер `CanvasOverlayPainter` (рамка выделения, marquee box, направляющие, ручки постоянного размера 8x8 dp при любом зуме) и контроллер взаимодействия `CanvasInteractionController` с коалесценцией непрерывных жестов `begin_gesture`/`update_gesture`/`commit_gesture`, отменой по клавише Escape с восстановлением состояния (0 записей Undo) и атомарной записью ровно 1 шага Undo при коммите. Создано 26 модульных и widget-тестов в `app/test/canvas_interaction_test.dart` и 5 Rust-тестов в `kadra_render`. Всего пройдено 101 тест Rust и 191 тест Flutter. Создана документация `docs/CANVAS_INTERACTION.md`. Сборки Linux и Web подтверждены.
- [x] **P4-04: Deterministic Text Shaping (`cosmic-text`) & Font Asset Sync**
  - **Scope:** Render multi-line styled text nodes in `kadra_render` using font bytes shared with `FontRegistry`, plus deterministic text shaping, BiDi, OpenType ligatures, kerning, font asset store synchronization with SHA-256 deduplication, and hit-testing for text nodes.
  - **Status:** Реализована детерминированная подсистема формирования и рендеринга текста на Rust с использованием `cosmic-text` (v0.19.0), `swash` и `fontdb`. В `kadra_render` внедрен потокобезопасный реестр шрифтов `FontManager` (`Arc<Mutex<FontManager>>`) со встроенными Apache-2.0 шрифтами `Noto Sans` и `Noto Sans Arabic` (работа без обращения к шрифтам хост-системы для 100% повторяемости). Реализована динамическая синхронизация шрифтов с контентно-адресуемым хранилищем `AssetStore` из `kadra_storage` с проверкой сигнатур (magic bytes) и SHA-256 дедупликацией. Сервис `TextShaper` выполняет advanced shaping: Unicode BiDi (RTL/LTR), арабские лигатуры и курсивное соединение, OpenType-лигатуры (`fi`, `fl`), кернинг, выравнивание текста (`Left`, `Center`, `Right`, `Justify`), перенос слов (`Wrap::Word`), расчет метрик строк и точных визуальных границ. В `CpuBackend` реализована растеризация `DrawCommand::DrawText`: субпиксельное позиционирование глифов, попиксельный альфа-блендинг в локальный пиксмап по формуле Porter-Duff Over и наложение через `tiny-skia` паттерн с поддержкой произвольных 2D-трансформаций (поворот, масштабирование, сдвиг, якорная точка), прозрачности и режимов наложения. В `kadra_render::hit_test` реализован расчет границ и точный hit-testing текстовых узлов. В `kadra_core` экспортированы FFI-структура `FfiLoadedFont` и методы сессии `list_fonts`, `load_font`, `sync_project_fonts`. В `packages/kadra_engine` добавлены чистая модель `EngineLoadedFont` и расширены методы сессий в `RenderGateway` (`NativeRenderGateway`, `FakeRenderGateway`). Добавлено 25 исчерпывающих тестов в `kadra_render/tests/text_rendering_tests.rs` и 3 теста в `kadra_engine/test/render_gateway_test.dart` (всего 126 тестов Rust и 194 теста Flutter пройдены). Создана документация `docs/TEXT_RENDERING.md`. Сборки Linux и Web подтверждены.
- [x] **P4-05: Layer Tree Panel & Context Inspector**
  - **Scope:** Build reorderable layer stack (visibility, lock, blend mode, opacity) and context-sensitive property inspector (alignment, fill, stroke, typography).
  - **Status:** Реализована полнофункциональная панель дерева слоёв (`LayerTreePanel`) и контекстно-зависимый инспектор свойств (`ContextInspector`), а также завершён этап стабилизации **P4-05 Stabilization & Regression Fixes** (`docs/P4_05_STABILIZATION.md`, `DECISIONS.md` ADR-0010):
    1. **Hierarchical Lock Propagation:** реализовано цикл-безопасное вычисление `effective_locked` (без сериализации в JSON и без влияния на рендер пикселей) в `kadra_render`, `kadra_core` FFI (`SceneNodeBounds.effective_locked`), `kadra_engine` (`EngineNodeBounds`) и всех контроллерах/инспекторах/гизмо `app`.
    2. **Deterministic Hierarchical Layer Ordering:** введён единый канонический порядок композиции `Scene::composition_order_indices()`, обратно-совместимое расширение `ReorderNode` с проверкой границ группы/трека, пересчётом `z_index`, синхронизацией `GroupNode.children_ids` и подавлением пустых Undo-записей; в `LayerTreePanel` реализован настоящий cross-row drag-and-drop.
    3. **Font Asset Identity Synchronization:** `FontManager::resolve_font` и `RenderSession` hit-test/bounds синхронизированы по `font_asset_id`; `TextNodeSnapshot.copyWith` исправлен через sentinel для явной очистки `fontAssetId: null`; `TypographyInspectorSection` выбирает только реально доступные шрифты и начертания атомарно (1 Undo).
    4. **AppSlider Gesture Transactions & Async Consistency:** `AppSlider` расширен жизненным циклом `onChangeStart`/`onChanged`/`onChangeEnd`/`onChangeCancel` (мышь, touch, клавиатура, accessibility, pointer-cancel, Escape, dispose); все 9 документных ползунков редактора подключены к транзакциям `ActiveGesture` (включая `UpdateShapeStyle` и `UpdateTextStyle`); внедрена FIFO-очередь без гонок с коалесценцией последнего значения и защитой от конфликтующих панельных жестов; устранена двойная инициализация `RustLib` в `NativeRenderGateway`.
    - **Верификация:** пройдены **155 Rust-тестов** (+21 в `p4_05_stabilization_tests.rs`), **239 Flutter/Dart-тестов** (+21 в `app/test/p4_05_stabilization_test.dart`, +4 сквозных нативных Linux FFI теста в `packages/kadra_engine/test/p4_05_native_integration_test.dart`, +2 теста `AppSlider`), `cargo fmt/check/clippy -D warnings`, `dart format`, `flutter analyze`, `flutter build linux --no-pub` и `flutter build web --no-pub`. Готово к переходу на **P4-06**.
- [x] **P4-05a: Persistent SQLite Project Storage, Autosave & Web In-Memory Notice**
  - **Scope:** Wire `kadra_storage` (SQLite WAL) through `kadra_core` FFI (`ProjectStorageSession`) and `kadra_engine` (`ProjectStorageGateway` / `NativeProjectStorageGateway`) into `NativeStorageProjectRepository` with debounced non-blocking autosave, flush on project/app close, visible write-error handling, and an in-memory storage notice on Web.
  - **Status:** Реализовано сквозное сохранение и загрузка проектов на диск (`<XDG_DATA_HOME|$HOME/.local/share>/kadra/storage/kadra.db` на Linux) с транзакционным `save_snapshot`, автосохранением (`ProjectAutoSaver`), сохранением при закрытии проекта/приложения (`AppLifecycleListener`), отображением ошибок записи без порчи предыдущего снапшота и предупреждением о несохраняемом хранилище на Web. Добавлены нативные Linux FFI и widget-тесты во временных папках.
- [x] **P4-05b: Canvas Add & Delete Elements (`AddNode` / `RemoveNode`)**
  - **Scope:** Add toolbar actions for Rectangle, Ellipse, and Text at visible viewport center with immediate selection, Delete button and `Delete`/`Backspace` shortcut (guarded during `EditableText` input and effective locks), cascade group deletion with single-step Undo restoration, and autosave integration.
  - **Status:** Реализовано через существующие `DocumentOp::AddNode`, `RemoveNode` и `Batch` без дублирования механизмов. Добавлены методы в `CanvasEditorController`, панель инструментов в `CanvasViewportScreen` на `kadra_design` + `AppIcons`, защита ввода и блокировок, 3 `WidgetTester`-теста и 1 сквозной нативный Linux FFI тест.
- [x] **P4-05c: Real PNG/JPEG Image Rendering, Asset Insert & Font/Image Reload Sync**
  - **Scope:** Decode/cache PNG & JPEG in `kadra_render` (`ImageCache` with size caps), render `DrawImage` with transforms/opacity/blend modes/`MediaFit` and broken-image placeholder, insert images from `AssetStore` preserving aspect ratio (1 Undo), auto-sync project fonts & images on open, and show Web capability notice.
  - **Status:** Реализованы `ImageCache` (`image` 0.25.10, MIT/Apache-2.0), реальный `CpuBackend::DrawImage`, `RegisterAsset`/`UnregisterAsset` в `kadra_doc`, `syncProjectImages`/`loadImageFromStore` в FFI и `kadra_engine`, `InsertImageDialog` и автосинхронизация в `CanvasViewportScreen`. Пройдены 158 Rust-тестов, 254 Flutter-теста, `flutter build linux` и `flutter build web`.
- [ ] **P4-06: Multi-Page Artboards & Reusable JSON Templates**
  - **Scope:** Add page strip (add/duplicate/reorder pages) and local JSON template loader.

---

## Phase P5 — Video Timeline, Audio & Interactive Preview (InShot Workflow)

- [ ] **P5-01: Media Probing, Waveform & Thumbnail Strip Generator (`kadra_media`)**
  - **Scope:** Extract duration, resolution, frame rate, audio peaks, and timeline thumbnail strips via background `CancellableJob`s.
- [ ] **P5-02: Multi-Track Timeline Widget in `app`**
  - **Scope:** Build virtualized timeline tracks (video, pip/overlay, text/stickers, audio), zoomable time ruler, and draggable playhead (`AppTypography.mono` timecode).
- [ ] **P5-03: Non-Linear Clip Editing Operations**
  - **Scope:** Implement split (`SplitClip`), trim in/out handles, slip, ripple delete, speed ramp, and magnetic snapping on the timeline.
- [ ] **P5-04: Keyframe Animation Curve Editor**
  - **Scope:** Allow adding/editing keyframes for position, scale, rotation, and opacity on any `SceneNode` across time.
- [ ] **P5-05: Real-Time Audio Mixing & A/V Clock Synchronization**
  - **Scope:** Master audio clock driving video frame presentation with volume, fade-in/out, and mute/solo per track.
- [ ] **P5-06: Adaptive Mobile vs. Desktop Editor Layout**
  - **Scope:** Docked 4-panel layout on `expanded`/`large` windows; swipeable bottom tool drawers and single-thumb timeline on `compact` phones.

---

## Phase P6 — GPU Shaders, Filters, Transitions & Proxy Media

- [ ] **P6-01: WGSL Color Grading & Filter Pipeline**
  - **Scope:** Exposure, contrast, saturation, temperature, vignette, blur, chroma key, and `.cube` 3D LUT shaders in `kadra_render`.
- [ ] **P6-02: Scene & Clip Transitions**
  - **Scope:** Cross-dissolve, directional wipe, slide, zoom, and dip-to-color transitions between adjacent clips.
- [ ] **P6-03: Automatic Background Proxy Transcoding**
  - **Scope:** Generate 540p/720p scrub proxies on import and toggle seamlessly between proxy preview and original media.
- [ ] **P6-04: Zero-Copy GPU Texture Integration (`irondash_texture`)**
  - **Scope:** Replace CPU pixel-buffer copies with `IOSurface` (macOS/iOS), `D3D11Texture2D` (Windows), and GL/Vulkan textures (Linux/Android).

---

## Phase P7 — Deterministic Render & Export Pipeline

- [ ] **P7-01: Static Image & Multi-Page PDF/SVG Exporter**
  - **Scope:** Export scenes to PNG (with alpha), JPEG, WebP, SVG, and PDF at arbitrary DPI/scale.
- [ ] **P7-02: Frame-Stepped Video & Audio Exporter (`kadra_media`)**
  - **Scope:** Offscreen deterministic render loop piping full-res frames to hardware encoders (H.264, HEVC, VP9, AV1) + AAC/Opus audio muxer.
- [ ] **P7-03: Export Queue UI with Progress, ETA & Instant Cancellation**
  - **Scope:** Modal/background export manager bound to `CancellableJob`, cleaning up partial files on cancel.
- [ ] **P7-04: Automated Golden Frame & A/V Sync Regression Suite**
  - **Scope:** Headless Rust + Dart test suite comparing exported frames against reference golden images.

---

## Phase P8 — Web Platform Adapters

- [ ] **P8-01: Compile `kadra_doc` & `kadra_core` to WASM (`flutter build web --wasm`)**
  - **Scope:** Verify FRB Web build pipeline and Web Worker initialization.
- [ ] **P8-02: OPFS & IndexedDB Project Storage Adapter**
  - **Scope:** Implement Web storage backend for `.kadra` projects and content-addressed blobs in Origin Private File System.
- [ ] **P8-03: WebCodecs + Mediabunny Demux/Decode/Encode/Mux Adapter**
  - **Scope:** Implement hardware-accelerated browser video decoding and MP4/WebM export via `WebCodecs` + `Mediabunny` (MPL-2.0).
- [ ] **P8-04: Web Capability Matrix & Graceful Degradation Banner**
  - **Scope:** Detect browser support (`WebGPU`, `WebCodecs`, `SharedArrayBuffer`, `OPFS`) and adapt export presets in the UI.

---

## Phase P9 — Optional Local AI Modules

- [ ] **P9-01: Local Model Download Manager & ONNX Runtime (`kadra_ai`)**
  - **Scope:** Opt-in model catalog with SHA-256 verification, local cache management, and cancel-safe `ort` execution.
- [ ] **P9-02: 1-Click Local Background Removal (Image & Video Mask)**
  - **Scope:** Run quantized segmentation model (RMBG-1.4 / MODNet) locally and store result as a non-destructive alpha mask node.
- [ ] **P9-03: Local Speech-to-Subtitles (Whisper ONNX)**
  - **Scope:** Transcribe audio tracks into timed caption nodes on the timeline with customizable typography presets.
