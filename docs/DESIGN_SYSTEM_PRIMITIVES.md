# Базовые компоненты форм и оверлеев (`docs/DESIGN_SYSTEM_PRIMITIVES.md`)

В рамках задачи **P3-01** в пакете `packages/kadra_design` реализован набор базовых UI-примитивов для диалогов, форм ввода, инспектора свойств и навигации будущего редактора Kadra.

Все компоненты построены исключительно на низкоуровневых примитивах Flutter (`package:flutter/widgets.dart`), дизайн-токенах Kadra и иконках Microsoft Fluent UI System Icons. **Использование библиотек Material 3 и Cupertino полностью исключено.**

---

## 1. Сводная таблица компонентов

| Компонент | Назначение | Базовый примитив Flutter | Ключевые возможности |
|---|---|---|---|
| `AppTextField` | Текстовое поле ввода | `EditableText`, `MouseRegion`, `GestureDetector` | Controlled/uncontrolled, placeholder, label, errorText, prefix/suffix, password obscure, multiline |
| `AppSlider` | Ползунок диапазона | `GestureDetector`, `FocusableActionDetector`, `CustomPaint`/`Stack` | Плавный драг, дискретные шаги, клавиатурные стрелки, PageUp/Down, Home/End, показ значения |
| `AppToggle` | Переключатель (Switch) | `AppPressable`, `AnimatedAlign`, `AnimatedContainer` | Плавная анимация, клавиатурный переключатель Space/Enter, label и description, Semantics |
| `AppTooltip` | Всплывающая подсказка | `OverlayPortal`, `CompositedTransformTarget`, `MouseRegion` | Показ по hover и focus, авто-позиционирование и переворот у границ экрана, отсутствие утечек памяти |
| `AppDialog` / `showAppDialog` | Модальное окно | `PageRouteBuilder`, `FocusScope`, `Shortcuts`/`Actions` | Focus trapping, возврат фокуса, закрытие по Escape и клику на барьер, адаптивная ширина |
| `AppPopover` | Привязанный оверлей (Flyout) | `OverlayPortal`, `AppPopoverController`, `SingleChildLayout` | Привязка к anchor, авто-переворот вверх/вниз при нехватке места, закрытие по клику вне и Escape |
| `AppSplitView` | Разделитель панелей | `LayoutBuilder`, `GestureDetector`, `FocusableActionDetector` | Горизонтальный/вертикальный сплит, drag разделителя, клавиатура, мин. размеры, защита от overflow |

---

## 2. Спецификация компонентов

### 2.1 `AppTextField`
- **Файл**: [`packages/kadra_design/lib/src/widgets/app_text_field.dart`](file:///home/auren/Projects/kadra/packages/kadra_design/lib/src/widgets/app_text_field.dart)
- **Состояния**: `default`, `hover`, `focus`, `disabled`, `error`.
- **Поддержка доступности**:
  - `Semantics(textField: true, enabled: enabled, label: label, hint: placeholder, value: ...)`.
  - Увеличенная область нажатия, фокусный контур (`theme.colors.focusRing` с размытием и прозрачностью).
- **Клавиатура**:
  - `Tab` / `Shift+Tab` — переход между полями;
  - `Enter` — вызов `onSubmitted` (в однострочном режиме) или перенос строки (в многострочном);
  - Полная поддержка системного IME, выделения текста и буфера обмена.

### 2.2 `AppSlider`
- **Файл**: [`packages/kadra_design/lib/src/widgets/app_slider.dart`](file:///home/auren/Projects/kadra/packages/kadra_design/lib/src/widgets/app_slider.dart)
- **Управление**:
  - Указатель: плавное перетаскивание ползунка или клик в любую точку дорожки;
  - Клавиатура:
    - `ArrowLeft` / `ArrowDown` — уменьшение на 1 шаг (или 2%);
    - `ArrowRight` / `ArrowUp` — увеличение на 1 шаг;
    - `PageDown` / `PageUp` — изменение на 5 шагов;
    - `Home` — мгновенный переход к `min`;
    - `End` — мгновенный переход к `max`.
- **Надёжность**: безопасная обработка вырожденных диапазонов (`min >= max`) без деления на ноль и исключений `NaN`.

### 2.3 `AppToggle`
- **Файл**: [`packages/kadra_design/lib/src/widgets/app_toggle.dart`](file:///home/auren/Projects/kadra/packages/kadra_design/lib/src/widgets/app_toggle.dart)
- **Управление**: клик мыши/касание или клавиши `Space` / `Enter` при наличии фокуса.
- **Доступность**: семантический узел `Semantics(toggled: value, enabled: enabled, label: label)`.

### 2.4 `AppTooltip`
- **Файл**: [`packages/kadra_design/lib/src/widgets/app_tooltip.dart`](file:///home/auren/Projects/kadra/packages/kadra_design/lib/src/widgets/app_tooltip.dart)
- **Триггеры**: наведение мыши (`hover` с настраиваемой задержкой `waitDuration`) или получение фокуса с клавиатуры (`focus` без задержки).
- **Позиционирование**: вычисление глобальных координат `targetRect` через `findRenderObject()`. Если расстояние до верхнего края экрана меньше 36 px, всплывающая подсказка автоматически смещается под элемент. Горизонтальные координаты центрируются и ограничиваются отступами от краёв экрана.
- **Управление памятью**: использование `OverlayPortal` гарантирует автоматическую очистку при удалении виджета из дерева (без висячих `OverlayEntry`).

### 2.5 `AppDialog` и `showAppDialog`
- **Файл**: [`packages/kadra_design/lib/src/widgets/app_dialog.dart`](file:///home/auren/Projects/kadra/packages/kadra_design/lib/src/widgets/app_dialog.dart)
- **Архитектура**:
  - `showAppDialog<T>` открывает кастомный `PageRouteBuilder` с полупрозрачным барьером `theme.colors.scrim`.
  - Перед открытием запоминается `FocusManager.instance.primaryFocus`. После закрытия диалога фокус автоматически возвращается вызвавшему элементу.
  - Внутри диалога используется `FocusScope(autofocus: true)` с изоляцией фокуса (Focus Trapping).
  - Нажатие клавиши `Escape` или клик на барьер (при `barrierDismissible: true`) закрывает окно.
  - Адаптивная ширина: автоматическое ограничение `min(screenWidth - padding, maxWidth)`.

### 2.6 `AppPopover`
- **Файл**: [`packages/kadra_design/lib/src/widgets/app_popover.dart`](file:///home/auren/Projects/kadra/packages/kadra_design/lib/src/widgets/app_popover.dart)
- **Контроллер**: `AppPopoverController` (`open()`, `close()`, `toggle()`, `isOpen`).
- **Позиционирование**: измеряет свободное пространство снизу и сверху от `targetRect`. Если снизу места недостаточно, оверлей автоматически разворачивается вверх.
- **Барьер**: прозрачный полноэкранный слой перехватывает клики вне всплывающего окна и корректно закрывает его.

### 2.7 `AppSplitView`
- **Файл**: [`packages/kadra_design/lib/src/widgets/app_split_view.dart`](file:///home/auren/Projects/kadra/packages/kadra_design/lib/src/widgets/app_split_view.dart)
- **Оси**: `Axis.horizontal` (колонки) и `Axis.vertical` (строки).
- **Ограничения**: жесткий контроль минимальных размеров `minLeadingSize` и `minTrailingSize`. При изменении размера окна `LayoutBuilder` динамически пересчитывает доступную область без вылетов `RenderFlex overflow`.
- **Клавиатура**: разделитель поддерживает фокус и изменение пропорций клавишами стрелок.

---

## 3. Интерактивная витрина компонентов

Для визуальной проверки и ручного тестирования компонентов в стартовый экран приложения ([`app/lib/src/shell/home_shell.dart`](file:///home/auren/Projects/kadra/app/lib/src/shell/home_shell.dart)) добавлена секция `_ComponentsShowcase`, демонстрирующая работу всех семи элементов в светлой и тёмной темах.
