# Спецификация схемы документа Kadra (`docs/DOCUMENT_SCHEMA.md`)

## 1. Обзор архитектуры

Крейт `kadra_doc` (`rust/crates/kadra_doc`) реализует единую пространственно-временную модель документа (Unified Spatio-Temporal Document Model).
Модель объединяет два типа рабочих процессов:
1. **Графический дизайн (Canva-style)**: многостраничные макеты, карточки, векторные формы, типографика, слои и стили.
2. **Видеомонтаж (InShot-style)**: многодорожечный таймлайн, видео- и аудиоклипы, наложения, ключевые кадры и временные интервалы.

Модель полностью изолирована от рендеринга, Flutter UI и внешних библиотек (FFmpeg, GPU, SQLite).

```mermaid
graph TD
    Project["Project (id, title, schema_version, settings)"]
    CanvasSpec["CanvasSpec (width, height, frame_rate, color_space, mode)"]
    AssetEntry["AssetEntry (id, hash, kind, ext, metadata)"]
    Scene["Scene / Page (id, name, duration)"]
    Track["Track (id, name, kind, volume, z_index)"]
    SceneNode["SceneNode (id, name, time_range, transform, opacity, kind)"]
    Transform2D["Transform2D (position, size, scale, rotation, anchor)"]
    Animatable["Animatable&lt;T&gt; (Static | Keyframed)"]
    NodeKind["NodeKind (Text | Shape | Image | Video | Audio | Group)"]

    Project --> CanvasSpec
    Project -->|1..*| AssetEntry
    Project -->|1..*| Scene
    Scene -->|0..*| Track
    Scene -->|0..*| SceneNode
    SceneNode --> Transform2D
    SceneNode --> NodeKind
    SceneNode -.->|optional ref| Track
    Transform2D --> Animatable
```

---

## 2. Основные типы данных

### 2.1 `Project`
Корневой объект документа Kadra:
- `id: ProjectId` — стабильный уникальный идентификатор проекта.
- `schema_version: u32` — целочисленная версия схемы (текущая: `1`).
- `title: String` — название проекта.
- `settings: CanvasSpec` — глобальные параметры холста, таймлайна и аудио.
- `created_at_ms: i64`, `updated_at_ms: i64` — временные метки создания и изменения (Unix epoch ms).
- `assets: Vec<AssetEntry>` — реестр зарегистрированных контентно-адресуемых медиафайлов.
- `scenes: Vec<Scene>` — упорядоченный список сцен (в режиме дизайна — страницы/артборды; в режиме видео — сцены/фрагменты монтажа).

### 2.2 `CanvasSpec`
Спецификация холста:
- `width: u32`, `height: u32` — размеры холста в пикселях (обязательно строго положительные).
- `frame_rate: FrameRate` — частота кадров в виде рациональной дроби `numerator / denominator` (поддерживаются 23.976, 24, 25, 29.97, 30, 50, 59.94, 60 FPS).
- `color_space: ColorSpace` — рабочее цветовое пространство (`srgb`, `display_p3`).
- `sample_rate: u32` — базовая частота дискретизации аудио (44 100 или 48 000 Гц).
- `mode: ProjectMode` — режим работы (`design`, `video`, `hybrid`).
- `background_color: ColorRgba` — цвет заливки холста.

### 2.3 `Scene`
Контейнер страницы или сцены:
- `id: SceneId` — уникальный идентификатор сцены.
- `name: String` — имя сцены (например, `"Page 1"` или `"Main Intro"`).
- `duration: TimeMicros` — длительность сцены в микросекундах (для страниц дизайна задаётся номинальное время, например 5 секунд; для видео — точная длительность).
- `tracks: Vec<Track>` — список дорожек таймлайна.
- `nodes: Vec<SceneNode>` — пространственные элементы, размещённые на сцене.

### 2.4 `Track`
Дорожка таймлайна:
- `id: TrackId` — уникальный идентификатор дорожки.
- `name: String` — название дорожки (например, `"Main Video"`, `"Music"`).
- `kind: TrackKind`:
  - `VideoPrimary` — основная видеодорожка.
  - `VisualOverlay` — наложения (B-roll, плашки, стикеры, титры).
  - `Audio` — аудиодорожка (голос, музыка, звуковые эффекты).
  - `Caption` — дорожка субтитров.
- `is_muted: bool`, `is_locked: bool`, `is_visible: bool`.
- `volume: Animatable<f64>` — уровень громкости дорожки.
- `z_index: i32` — порядок наложения.

### 2.5 `SceneNode`
Универсальный элемент сцены:
- `id: NodeId` — уникальный идентификатор узла.
- `name: String` — читаемое имя.
- `time_range: TimeRange` — временной интервал `[start, start + duration)` активности узла на сцене.
- `track_id: Option<TrackId>` — опциональная привязка к дорожке таймлайна.
- `parent_id: Option<NodeId>` — опциональная привязка к родительской группе (с проверкой на отсутствие циклов).
- `transform: Transform2D` — 2D-трансформация.
- `opacity: Animatable<f64>` — непрозрачность (0.0 .. 1.0).
- `blend_mode: BlendMode` — режим наложения (`normal`, `multiply`, `screen`, `overlay`, `darken`, `lighten`, `color_dodge`, `color_burn`, `hard_light`, `soft_light`, `difference`, `exclusion`).
- `is_visible: bool`, `is_locked: bool`, `z_index: i32`.
- `kind: NodeKind` — полезная нагрузка узла:
  - `Text(TextNode)`: текст, семейство шрифта, размер, насыщенность, цвет, выравнивание, трекинг (`letter_spacing`), межстрочный интервал (`line_height`), опциональный идентификатор шрифтового ассета (`font_asset_id: Option<AssetId>`).
  - `Shape(ShapeNode)`: геометрическая фигура (`Rectangle`, `RoundedRectangle`, `Ellipse`, `Polygon`, `Star`), заливка `ShapeFill` и обводка `ShapeStroke`.
  - `Image(ImageNode)`: ссылка на `asset_id` и режим масштабирования `MediaFit` (`contain`, `cover`, `fill`, `none`).
  - `Video(VideoNode)`: ссылка на `asset_id`, `source_in_us`, скорость `speed`, громкость `volume`, mute.
  - `Audio(AudioNode)`: ссылка на `asset_id`, `source_in_us`, скорость, громкость, mute.
  - `Group(GroupNode)`: список идентификаторов дочерних узлов `children_ids`.

### 2.6 `Transform2D`
2D-трансформация с возможностью анимации свойств:
- `position: Animatable<Point2D>` — координаты якорной точки на холсте.
- `size: Size2D` — естественный размер элемента (ширина и высота в пикселях).
- `scale: Animatable<Scale2D>` — коэффициенты масштабирования по осям X и Y (1.0 = 100%).
- `rotation_deg: Animatable<f64>` — угол поворота в градусах вокруг якорной точки.
- `anchor: Point2D` — нормализованные координаты якорной точки `(0.5, 0.5)` (центр элемента) или `(0.0, 0.0)` (левый верхний угол).

### 2.7 `Animatable<T>` и `Keyframe<T>`
Универсальное свойство с поддержкой ключевых кадров:
- `Animatable::Static { value: T }` — статическое неизменяемое значение.
- `Animatable::Keyframed { keyframes: Vec<Keyframe<T>> }` — последовательность ключевых кадров, упорядоченных по возрастанию времени.
- `Keyframe<T>`:
  - `time: TimeMicros` — временная метка кадра.
  - `value: T` — значение свойства.
  - `easing: EasingKind` — функция сглаживания (`Linear`, `EaseIn`, `EaseOut`, `EaseInOut`, `Step`, `CubicBezier`, `Spring`).

### 2.8 `AssetEntry`
Запись зарегистрированного файла в реестре ассетов:
- `id: AssetId` — уникальный идентификатор.
- `name: String` — исходное имя файла.
- `hash: String` — криптографический хэш (SHA-256 / BLAKE3) содержимого для дедупликации и контентной адресации.
- `kind: AssetKind` (`image`, `video`, `audio`, `svg`, `font`, `other`).
- `file_extension: String` — расширение без точки.
- `byte_size: u64` — размер в байтах.
- `metadata: AssetMetadata` — опциональные метаданные (ширина, высота, длительность, mime-тип).

---

## 3. Формат хранения времени (`TimeMicros`)

Для предотвращения накопления погрешностей чисел с плавающей точкой (`f32`/`f64`) при многочасовом воспроизведении и нецелых частотах кадров (например, 29.97 FPS = 30 000 / 1001), все временные метки и длительности хранятся в **целочисленных микросекундах (`i64`)**:
- $1 \text{ секунда} = 1\,000\,000 \text{ µs}$.
- $1 \text{ миллисекунда} = 1\,000 \text{ µs}$.
- При $60 \text{ FPS}$ один кадр длится $16\,666 \text{ µs}$ (с периодической коррекцией остатка).
- При $29.97 \text{ FPS}$ время кадра рассчитывается как $(N \times 1001 \times 1\,000\,000) / 30\,000$.
- Диапазон `i64`: $\pm 9 \times 10^{18} \text{ µs} \approx 292\,000$ лет, что гарантирует отсутствие переполнения.
- В JSON сериализуется прозрачно как обычное целое число (`#[serde(transparent)]`).

---

## 4. Версионирование схемы

- Поле `schema_version: u32` в корневом объекте `Project` определяет версию схемы.
- Текущая константа: `CURRENT_SCHEMA_VERSION = 1`.
- Правила валидации:
  - Документы с версией `0` или версией, превышающей `CURRENT_SCHEMA_VERSION`, отвергаются с понятной ошибкой `UnsupportedSchemaVersion`.
  - В будущих версиях при изменении схемы будет реализован механизм миграции (`migrate_project(json, from_ver, to_ver)`).

---

## 5. Валидация целостности (`Validate`)

Тип `Project` и все его составные части реализуют трейт `Validate`, проверяющий:
1. **Размеры холста**: `width > 0` и `height > 0`.
2. **Частота кадров**: `numerator > 0` и `denominator > 0`.
3. **Уникальность идентификаторов**: все `ProjectId`, `SceneId`, `TrackId`, `NodeId`, `AssetId` уникальны в рамках проекта.
4. **Временные интервалы**: `start >= 0`, `duration >= 0`.
5. **Числовая корректность**: отсутствие значений `NaN` и `Infinity` во всех координатах, размерах, масштабах, поворотах, прозрачности и ключевых кадрах.
6. **Ключевые кадры**: монотонное неубывание временных меток $t_0 \le t_1 \le \dots \le t_n$ и неотрицательное время.
7. **Целостность ссылок**:
   - `node.track_id` ссылается на существующую дорожку в сцене.
   - `node.parent_id` ссылается на существующий узел в сцене без циклических зависимостей (`CyclicHierarchy`).
   - `ImageNode.asset_id`, `VideoNode.asset_id`, `AudioNode.asset_id` ссылаются на существующие записи в `project.assets`.

---

## 6. Механизм обратимых операций (`DocumentOp`) и `CommandProcessor`

### 6.1 Архитектура обратимых операций
Для эффективной реализации Undo/Redo без клонирования или сериализации всего дерева `Project` на каждое действие пользователя, каждое атомарное изменение выражается операцией `DocumentOp`:
- Метод `op.apply_to_project(&mut Project) -> Result<DocumentOp, OpError>` выполняет валидацию предварительных условий, производит точечную мутацию документа и возвращает **обратную операцию (`inverse op`)**.
- Применение обратной операции возвращает исходную операцию, что обеспечивает детерминированный цикл Undo/Redo.
- Затраты памяти составляют $O(\Delta)$ (размер изменяемых данных — строки текста, параметры трансформации, удалённый узел), а не $O(M)$ (размер всего документа).

### 6.2 Типы операций `DocumentOp`
1. `AddNode { scene_id, node, index }`:
   - Вставляет узел на позицию `index` (или в конец).
   - Инверсия: `RemoveNode { scene_id, node_id, index, removed_node }`.
2. `RemoveNode { scene_id, node_id, index, removed_node }`:
   - Удаляет узел, проверяя отсутствие зависимых дочерних узлов (`parent_id`).
   - Инверсия: `AddNode { scene_id, node, index }` с восстановлением на точный исходный индекс.
3. `UpdateTransform { scene_id, node_id, new_transform, old_transform }`:
   - Заменяет 2D-трансформацию узла (предварительно проверяя отсутствие `NaN`/`Infinity`).
   - Инверсия: обратная замена на `old_transform`.
4. `UpdateOpacity { scene_id, node_id, new_opacity, old_opacity }`:
   - Заменяет непрозрачность узла.
5. `UpdateText { scene_id, node_id, new_text, old_text }`:
   - Заменяет текст узла (с проверкой, что узел действительно является `TextNode`).
6. `ReorderNode { scene_id, node_id, from_index, to_index, to_sibling_index, validate_parent, target_parent_id, validate_track, target_track_id, new_z_index, old_z_index, new_children_ids }`:
   - Переставляет узел в каноническом иерархическом порядке `Scene::composition_order_indices()` в рамках его родительской группы и трека (опциональные поля имеют `#[serde(default)]` для полной обратной совместимости).
   - Отклоняет перенос между разными группами или треками, согласованно пересчитывает `z_index` и синхронизирует `GroupNode.children_ids`.
   - Подавляет пустые перестановки (0 записей Undo при отсутствии изменения порядка).
   - Инверсия: точно восстанавливает исходный индекс в `scene.nodes`, исходный `z_index` и исходный `children_ids`.
7. `AddTrack { scene_id, track, index }` / `RemoveTrack { scene_id, track_id, index, removed_track }`:
   - Добавление и удаление дорожек таймлайна (с проверкой отсутствия узлов, привязанных к удаляемой дорожке).
8. `RenameScene { scene_id, new_name, old_name }`:
   - Переименование сцены/страницы.
9. `SetParentNode { scene_id, node_id, new_parent_id, old_parent_id }`:
   - Изменение или сброс родительского узла (с валидацией отсутствия циклических зависимостей).
10. `Batch { operations }`:
    - Составная транзакция, объединяющая несколько действий в одну атомарную команду.

### 6.3 Атомарность транзакций (`Batch`)
- Операции внутри `Batch` применяются последовательно.
- Если на шаге $k$ возникает ошибка (например, некорректный ID или конфликт типов), все ранее применённые операции $0 \dots k-1$ немедленно **откатываются в обратном порядке** с помощью их обратных операций.
- Документ гарантированно остаётся в исходном состоянии, в историю Undo ничего не попадает.
- При успешном выполнении всех операций инверсии собираются в обратном порядке, позволяя отменить всю группу одной командой `undo()`.

### 6.4 Управление историей (`CommandProcessor`)
`CommandProcessor` инкапсулирует `Project`, стек отмены `undo_stack: VecDeque<DocumentOp>` и стек повтора `redo_stack: Vec<DocumentOp>`:
- **Ограничение истории**: настраиваемый предел `max_history` (по умолчанию 100 записей). При превышении лимита старейшие записи удаляются из начала очереди `VecDeque::pop_front()` за $O(1)$.
- **Очистка Redo-ветки**: применение любой новой операции после серии `undo()` очищает `redo_stack`.
- **Защита от несогласованности**: неуспешные операции не меняют ни документ, ни историю.

### 6.5 Анализ сложности и особенности `Vec`-структуры
В текущей реализации узлы сцены хранятся в непрерывном векторе `Vec<SceneNode>`:
1. **Поиск узла по ID**: $O(N)$, где $N$ — количество узлов в сцене.
   - Для типичных документов ($N \le 1\,000$) последовательное сканирование непрерывной памяти в кэше L1/L2 процессора занимает микросекунды (~2–10 мкс), что на практике быстрее хэш-таблиц с указателями.
2. **Мутация свойств (`UpdateTransform`, `UpdateText`, `UpdateOpacity`)**: $O(N)$ на поиск + $O(1)$ на точечное изменение и создание инверсии.
3. **Вставка/удаление узла (`AddNode`, `RemoveNode`, `ReorderNode`)**: $O(N)$ из-за сдвига элементов в векторе.
4. **Отмена/повтор (`undo`, `redo`)**: $O(1)$ извлечение из стека + сложность инверсной операции.
5. **Ограничения**: если документ содержит десятки тысяч объектов ($N > 10\,000$) на одной сцене, частые вставки и удаления в начало вектора могут вызывать задержки из-за перемещения памяти. В будущих версиях для таких объёмов при необходимости может быть добавлен индекс `HashMap<NodeId, usize>` или B-дерево слоёв.

### 6.6 Коалесценция высокочастотных жестов (Continuous Gesture Coalescing)
Интерактивные манипуляции указателем (перетаскивание, масштабирование, поворот, скраббинг прозрачности) генерируют события с частотой 60–120 Гц. Добавление записи Undo на каждый шаг движения приводит к переполнению стека истории и невозможности вернуть объект в исходное положение за один шаг.

В `CommandProcessor` реализован жизненный цикл непрерывного жеста:
1. **`begin_gesture(label)` / `begin_gesture_with_id(id, label)`**:
   - Инициализирует сессию `ActiveGesture`.
   - Защита от конфликтов: вызов любого другого изменения (`apply`, `undo`, `redo`, `clear_history` или повторного `begin_gesture`) во время активного жеста возвращает `Err(OpError::GestureInProgress)`.
2. **`update_gesture_transform` / `update_gesture_opacity` / `update_gesture_text` / `update_gesture_shape_style` / `update_gesture_text_style` / `update_gesture`**:
   - При первом касании конкретного узла фиксирует его исходное состояние в `initial_transforms`, `initial_opacities`, `initial_texts`, `initial_shape_styles` или `initial_text_styles`.
   - Выполняет быструю локальную валидацию (например, отсутствие `NaN`/`Infinity` во входящих координатах) без вызова ресурсоёмкой глобальной валидации всего проекта.
   - Производит in-place мутацию узла для интерактивного предпросмотра.
   - **Промежуточные шаги не попадают в Undo-стек и не клонируют документ.**
   - При ошибке валидации документ остаётся в предыдущем валидном состоянии.
3. **`commit_gesture()`**:
   - Сравнивает итоговые значения затронутых узлов с исходными.
   - **Подавление холостых записей**: если чистых изменений нет (объект вернулся в исходную точку или жест был пустым), Undo-запись не создаётся, а Redo-стек не очищается (возвращает `Ok(false)`).
   - Если изменён один объект: создаёт ровно одну обратимую операцию и помещает её в `undo_stack`.
   - Если изменено несколько объектов (мультивыделение): упаковывает все изменения в единый атомарный `DocumentOp::Batch`.
   - Очищает `redo_stack`, ограничивает историю `max_history` и сбрасывает активный жест.
4. **`cancel_gesture()`**:
   - При отмене жеста (например, нажатие `Esc` или срыв указателя за экран) восстанавливает исходные значения всех затронутых сущностей.
   - `undo_stack` и `redo_stack` остаются полностью неизменными.
   - Повторный вызов `commit_gesture` после отмены возвращает `Err(OpError::NoActiveGesture)`.

**Производительность**:
- Выделенная память при жесте пропорциональна только количеству затронутых объектов ($K \le 50$), а не размеру сцены ($N$).
- Промежуточный кадр обновления занимает $< 1$ мкс (поиск в непрерывном массиве + локальная проверка + присвоение полей), что с запасом удовлетворяет целевому сценарию 60–120 FPS.

---

## 7. Ограничения текущей реализации

1. **Без логики интерполяции ключевых кадров**: `Animatable<T>` хранит ключевые кадры и параметры сглаживания, но вычисление промежуточных значений во времени $t$ вынесено в будущий модуль `kadra_render` / `kadra_animation`.
2. **Без сохранения на диск и SQLite**: сохранение/загрузка осуществляется в память через JSON (`Project::to_json`, `Project::from_json`); сохранение в SQLite WAL реализуется в задаче **P2-04**.
3. **Без GPU-рендеринга и декодирования медиа**: графические примитивы и узлы хранят декларативное состояние для последующей передачи в `wgpu`/композитор.

---

## 8. Возможности расширения

- **`NodeKind`** помечен атрибутом `#[non_exhaustive]`, что позволяет добавлять новые типы узлов (например, `StickerNode`, `VectorPathNode`, `AdjustmentNode`, `ParticleNode`) без нарушения обратной совместимости.
- **`AssetKind`**: реестр поддерживает произвольные типы файлов через вариант `Other` и расширяемые метаданные `AssetMetadata`.
- **`EasingKind`**: структура поддерживает произвольные кривые Безье `CubicBezier` и физические пружины `Spring`.
- **Сериализация**: формат модели спроектирован так, чтобы в будущем поддержать бинарный формат `postcard` для компактного блочного хранения снапшотов в SQLite.

---

## 9. Интеграция с Flutter через DocumentGateway & EngineDocumentSession

В рамках задачи **P2-05** единая модель документа и процессор обратимых команд подключены к Dart/Flutter через `EngineGateway`:

```mermaid
graph TD
    FlutterUI["Flutter Editor / Shortcuts (Undo/Redo)"]
    DocGateway["DocumentGateway (Interface)"]
    NativeGateway["NativeEngineGateway"]
    FakeGateway["FakeEngineGateway (Tests)"]
    WebGateway["WebEngineGateway (WASM Stub)"]
    DegradedGateway["DegradedEngineGateway (Fallback)"]
    NativeSession["NativeDocumentSession (Dart)"]
    FRB["flutter_rust_bridge v2.13.0 (SSE / C-ABI)"]
    RustSession["DocumentSession (Rust Arc<Mutex<Option<CommandProcessor>>>)"]
    CmdProc["CommandProcessor (kadra_doc)"]

    FlutterUI --> DocGateway
    DocGateway <|-- NativeGateway
    DocGateway <|-- FakeGateway
    DocGateway <|-- WebGateway
    DocGateway <|-- DegradedGateway

    NativeGateway -->|creates| NativeSession
    NativeSession -->|FFI calls| FRB
    FRB --> RustSession
    RustSession --> CmdProc
```

### 9.1 Архитектурные принципы FFI-моста
1. **Изоляция сессий**: каждая открытая вкладка или документ инкапсулируется в собственный изолированный экземпляр `DocumentSession` (в Rust — `Arc<Mutex<Option<CommandProcessor>>>`). Операции в одном документе не влияют на историю и состояние других документов.
2. **Безопасность памяти и закрытие ресурсов**: метод `close()` явно сбрасывает внутренний `CommandProcessor` (`Option::take()`), освобождая память документа и очереди Undo/Redo. Повторные попытки вызова операций над закрытой сессией генерируют исключение `StateError` в Dart и ошибку `SessionClosed` в Rust.
3. **Производительность жестов (No Heavy FFI Serialization on Drag)**:
   - При интерактивном перетаскивании или повороте (`updateGesture`) передаётся только компактный JSON локальной операции (`scene_id`, `node_id`, `new_transform`).
   - Полное дерево проекта (`Project`) **не сериализуется и не передаётся через FFI** во время движения указателя, что гарантирует работу на частоте 60–120 FPS без просадок и задержек GC.
   - Снимок документа `getJson()` запрашивается только при инициализации, явном экспорте или завершении жеста (`commitGesture`).
4. **Типизированная иерархия операций в Dart**: sealed класс `DocumentOp` (`AddNodeOp`, `RemoveNodeOp`, `UpdateTransformOp`, `UpdateOpacityOp`, `UpdateTextOp`, `RenameSceneOp`, `BatchOp`, `CustomDocumentOp`) обеспечивает строгую проверку типов на стороне Dart перед отправкой в FFI.
5. **Границы платформ и Graceful Degradation**:
   - `NativeEngineGateway`: реальный FFI-мост к `libkadra_core.so`.
   - `FakeEngineGateway`: чистая Dart-реализация сессии для быстрых и изолированных виджет-тестов без сборки нативных библиотек.
   - `WebEngineGateway`: выбрасывает информативный `UnsupportedError` с указанием необходимости компиляции `kadra_core` в WebAssembly (запланировано в этапе **P8-01**).
   - `DegradedEngineGateway`: выбрасывает `StateError` при попытке работы с документом при повреждённом или отсутствующем нативном движке.
