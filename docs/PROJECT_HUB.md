# Архитектура и спецификация Project Hub (`docs/PROJECT_HUB.md`)

В рамках задачи **P3-02** реализован главный экран управления проектами **Project Hub** и модальный диалог создания проекта с пресетами соотношений сторон холста.

Экран построен на базе кастомной дизайн-системы Kadra (`kadra_design`), не использует Material или Cupertino и адаптируется под любые размеры окон и устройств.

---

## 1. Структура экрана `ProjectHubView`

Экран [`app/lib/src/projects/project_hub_view.dart`](file:///home/auren/Projects/kadra/app/lib/src/projects/project_hub_view.dart) состоит из следующих секций:

1. **Заголовок Kadra**:
   - Название приложения (`theme.typography.display`);
   - Подзаголовок «Free, local-first design & video editor»;
   - Кнопка быстрого переключения темы (светлая/тёмная);
   - Главная кнопка действия «New Project» (`AppButtonVariant.primary`, иконка `AppIcons.add`).

2. **Индикатор состояния нативного движка (`EngineStatus`)**:
   - Отображает текущий статус ядра (`ready`, `degraded`, `initializing`, `failed`) и версию бэкенда (`rust-core`, `web-adapter`, `fake`).

3. **Баннер восстановления после сбоя (`CrashRecoveryBanner`)**:
   - Отображается **только при наличии подтверждённого recovery-состояния**;
   - Содержит название проекта, его размеры и дату;
   - Действия: «Recover Project» (восстановление проекта в активный список) и «Dismiss» (отклонение снимка).

4. **Поисковая строка (`AppTextField`)**:
   - Полнотекстовая фильтрация проектов по названию в реальном времени;
   - Иконка поиска `AppIcons.search` и кнопка быстрой очистки запроса.

5. **Адаптивная сетка недавних проектов (`GridView`)**:
   - Заголовок «Recent Projects» со счётчиком элементов;
   - Адаптивное количество колонок в зависимости от доступной ширины окна:
     - $< 540$ px: 1 колонка (телефоны);
     - $540 \dots 880$ px: 2 колонки (планшеты, узкие окна);
     - $880 \dots 1200$ px: 3 колонки (ноутбуки);
     - $\ge 1200$ px: 4 колонки (широкоформатные мониторы).
   - Карточки проектов `ProjectCard` с векторной миниатюрой пропорций холста, типом проекта (Design / Video), размерами и датой изменения.

6. **Состояния экрана**:
   - **Empty State**: дружелюбное пустое состояние с иконкой `AppIcons.folderOpen`, пояснением и кнопкой создания первого проекта.
   - **Loading State**: индикатор асинхронной загрузки проектов.
   - **Error State**: информативный баннер об ошибке с кнопкой повтора «Retry».

---

## 2. Диалог создания проекта (`New Project Dialog`)

Диалог [`app/lib/src/projects/widgets/new_project_dialog.dart`](file:///home/auren/Projects/kadra/app/lib/src/projects/widgets/new_project_dialog.dart) открывается через `showAppDialog` поверх полупрозрачного барьера и предлагает стандартные пресеты:

| Пресет | Размеры (px) | Пропорции | Тип по умолчанию | Иконка | Описание |
|---|---|---|---|---|---|
| **Instagram Post** | 1080 × 1080 | 1:1 | Design | `AppIcons.design` | Квадратный пост для соцсетей |
| **Story / Reel** | 1080 × 1920 | 9:16 | Video | `AppIcons.videoClip` | Вертикальное короткое видео или сторис |
| **YouTube** | 1920 × 1080 | 16:9 | Video | `AppIcons.videoClip` | Горизонтальное Full HD видео |
| **Presentation 16:9** | 1920 × 1080 | 16:9 | Design | `AppIcons.design` | Презентации, слайды, горизонтальные артборды |
| **Custom** | Настраиваемые | Пользовательские | Выбирается | `AppIcons.settings` | Ручной ввод ширины и высоты (до 16 384 px) |

### Валидация и безопасность ввода
- Название проекта обязательно (кнопка создания неактивна при пустом названии);
- В режиме «Custom» поля ширины и высоты валидируются на лету:
  - Значения должны быть строго положительными ($> 0$);
  - Максимальный размер ограничен $16\,384$ px (предел текстур большинства современных GPU);
  - Ошибки ввода отображаются непосредственно под соответствующими полями ввода в цвете `colors.danger`.
- Поддерживается отправка формы по клавише `Enter` в полях ввода.

---

## 3. Архитектура данных (`ProjectRepository`)

Для разделения логики UI и физического хранения введена абстракция:

```mermaid
graph TD
    UI["ProjectHubView / NewProjectDialog"]
    Provider["projectsListProvider (Riverpod)"]
    RepoInterface["ProjectRepository (Interface)"]
    InMemoryRepo["InMemoryProjectRepository (In-Memory)"]
    NativeRepo["NativeStorageProjectRepository (Future SQLite WAL)"]
    DocGateway["DocumentGateway (kadra_engine)"]

    UI --> Provider
    Provider --> RepoInterface
    RepoInterface <|-- InMemoryRepo
    RepoInterface <|-- NativeRepo
    Provider -.->|creates document session| DocGateway
```

### 3.1 Текущая реализация: `InMemoryProjectRepository`
В текущей версии (P3-02) проекты сохраняются в оперативной памяти сессии через [`InMemoryProjectRepository`](file:///home/auren/Projects/kadra/app/lib/src/projects/in_memory_project_repository.dart).

> [!IMPORTANT]
> **Ограничение текущего этапа**: проекты, созданные в Project Hub, существуют только во время текущего запуска приложения и не сохраняются на диск после закрытия процесса. В `kadra_storage` уже реализован полнофункциональный движок SQLite WAL (`ProjectStore`), однако мост FFI между Dart и SQLite запланирован в этапах дальнейшей интеграции хранилища.

При создании проекта `ProjectsListNotifier` параллельно инициирует создание документа в `DocumentGateway`, если нативный движок запущен и готов.

---

## 4. Доступность и темы

1. **Клавиатурная навигация**:
   - Все карточки проектов кликабельны и доступны для фокуса клавишей `Tab`;
   - Пресеты в диалоге поддерживают выбор клавишами `Enter`/`Space`;
   - Диалог создания поддерживает закрытие по клавише `Escape`.
2. **Семантика**:
   - Карточки содержат развёрнутые семантические описания для скринридеров (название, размеры, дата изменения);
   - Баннер восстановления помечен как `liveRegion`.
3. **Цветовые схемы**:
   - Полноценная поддержка тёмной (`dark`) и светлой (`light`) тем с контрастными контурами фокуса (`focusRing`).
