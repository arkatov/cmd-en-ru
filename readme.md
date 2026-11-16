# CMD En-Ru

[English](#english) · [Русский](#русский)

## English

A lightweight macOS utility for Command-key EN/RU switching, a caret language indicator, on-device dictation and keyboard layout correction. Built with Swift.

### Features

- Tap Left Command alone for English or Right Command alone for Russian. Regular keyboard shortcuts are preserved.
- A blue dot means EN; a red dot means RU. Adjust its size and vertical position with a live size preview.
- Choose English or Russian in Settings; keyboard layout changes do not change the interface.
- Menu bar controls include pause, indicator visibility, launch at login, settings, permissions, and About.
- Keyboard layout and Russian spelling correction are optional. Spelling changes apply after Space; ambiguous suggestions are preserved. The configurable shortcut converts the selection, or selects and converts all text in the focused input when there is no selection.
- Optional local learning from Cmd+Z protects words whose autocorrection you undo. Settings show verified correction/undo counts and let you clear learning. No text history is stored; learned tokens are saved as salted hashes.
- Automatic corrections leave Finder and Save As file-name fields alone; Command switching remains available.
- Settings are saved automatically. Close the window with the close button or Cmd+W.

### Local dictation

Enable **Dictation** in Settings and download the models (about 3.1 GB, stored in
Application Support, separately from the DMG). Requires Apple Silicon and macOS
14 or later. Models are pinned and verified with SHA-256. After downloading,
recognition and correction work locally without an account or API key.

- Hold **Fn** to talk; release to recognize, correct and insert.
- **Fn+Space** starts/stops hands-free recording. **Esc** cancels.
- **Control+Command+V** inserts the last transcript (memory-only until quit).
- Language is detected independently of the keyboard layout. Russian and English
  can also be selected explicitly.
- Whisper Large v3 Turbo recognizes speech; Qwen3 4B corrects spelling, grammar
  and punctuation. Dictionary entries guide the editor. Correction is optional.
- Chat mode automatically recognizes the native Telegram app: lowercase start,
  no final period; commas, question/exclamation marks and ellipses remain.
- The floating bar animates with microphone level and shows processing status.
- If the focused app, field or selection changes, the app shows a copyable result
  instead of inserting into an unexpected target. Secure input is excluded.

Set **System Settings → Keyboard → Press 🌐 key to → Do Nothing** if Fn also
triggers a system action. The system input device is used as the microphone.
Recording is limited to two minutes. Silence is filtered, but recognition and
correction can still make mistakes; review important names and numbers.

### Permissions and privacy

Enable **System Settings → Privacy & Security → Input Monitoring** for layout switching. The caret indicator also requires **Accessibility**.

If a Save As field restores another layout even with CMD En-Ru quit, check **System Settings → Keyboard → Text Input → Edit… → Automatically switch to a document’s input source**. Turn it off if you want one shared input source across windows. This is a macOS preference; the app does not change it automatically.

The app does not keep a keystroke log. Optional layout correction reads at most 64 UTF-16 units before the caret during typing; manual conversion reads the selection, or all text in the focused field when nothing is selected (up to 32768 UTF-16 units). If a web editor does not support range reads, the focused field (up to 32768 UTF-16 units) is read transiently to extract that range. This text is processed locally, without history or upload. Accessibility locates the selection and caret and inserts dictated text into the verified target. Dictation requests **Microphone** access on first use. Audio is held in memory and is not uploaded or saved. There is no persistent transcript history; the last transcript remains in memory for repeat insertion until quit. Dictionary entries and preferences are stored locally. About does not require Desktop access. Clicking the author's email opens your email app.

Some editors do not expose caret coordinates: the indicator may be unavailable or follow with a delay. Secure Input may prevent switching and indicator updates. The app does not recolor the system caret.

### Drag-and-drop installation

Open the DMG from Releases and drag **CMD En-Ru.app** onto **Applications**. Quit the running app before replacing it. Then launch the copy in Applications and enable Input Monitoring and Accessibility if requested.

### Build

Requires Apple Silicon, macOS 14+, Xcode Command Line Tools and network access for the initial dependency download. Swift packages are locked in `Package.resolved`. `build-native.sh` builds a pinned llama.cpp revision with Metal and without external runtime libraries; its isolated CMake tool is build-only. From the repository root:

```sh
./build.sh
```

The script builds `CMD En-Ru.app`, generates icon sizes from the source PNG, applies a local ad hoc signature, and runs gesture tests. The binary targets the build computer's architecture. The app is not signed with a Developer ID certificate or notarized by Apple.

Git does not preserve custom Finder icon metadata. Run the build after cloning to restore it. Open the app and grant the required permissions; macOS may request them again after a rebuild.

### Update from the project

Build and verify the project copy first, including its icon and Finder version. Commit and push the completed version, then run:

```sh
./install.sh
```

The script requires a clean, published commit. It archives the previous installed copy as a ZIP, copies the finished bundle to `/Applications/CMD En-Ru.app`, and checks that its files and icon metadata match the project copy. If installation fails, it restores the backup. There is no separate installer app.

### Checks

```sh
'CMD En-Ru.app/Contents/MacOS/CMD En-Ru' --self-test
'CMD En-Ru.app/Contents/MacOS/CMD En-Ru' --list
python3 verify-copy.py 'CMD En-Ru.app' '/Applications/CMD En-Ru.app'
```

### Versions

#### v1.4.4

The floating dictation bar hides during fullscreen viewing and returns on the desktop.

#### v1.4.3

Route dictated paste through the macOS keyboard session for focused editable fields, including browser editors.

#### v1.4.2

Recover from recognition timeouts and interruptions so the next dictation can start without restarting the app. Use Telegram’s normal paste action to insert dictated text.

#### v1.4.1

Added the optional **Omit period for one sentence** switch in Dictation, off by default. It removes a final period only for a single sentence, preserving multi-sentence punctuation, question/exclamation marks, ellipses, numbers, URLs and initials. Chat mode retains its own punctuation rules. A separate **Lowercase short phrases** option formats 1–2 words with a lowercase start and no final period, while preserving dictionary names, question and exclamation marks. Both options are off by default.

#### v1.4.0

Manual Command selection is applied before the next character; subsequent typing cancels retries only. Improved Command switching around Save dialogs and delayed focus changes; manual Command input cancels pending automatic correction. Valid word prefixes such as `ассистент(а)` and `images` are preserved, and affectionate noun forms such as `котейка` and `медведик` are no longer replaced with unrelated words. Automatic correction excludes file-name fields.

Codex dictation uses normal paste to update its web editor instead of relying on an Accessibility text setter.

Added local Undo-based learning with bounded hashed exceptions, visible verified correction/undo counters and a reset control. Each model now shows its actual allocated disk size.

#### v1.3.5

Added local Russian spelling correction after Space: `карова → корова`, `изза → из-за`, `изпод → из-под`, `понад → по-над`. Suggestions are ranked by spelling distance; ambiguous guesses are preserved. No additional model or runtime dependency is required.

Automatic layout correction now recognizes Russian letters typed with EN punctuation keys: `jib,rf → ошибка`, `[kt, → хлеб`, `;bpym → жизнь`. Both source and target are still checked against macOS dictionaries; punctuation alone, mixed scripts, emails and unknown conversions are preserved.

#### v1.3.4

Microphone startup notifications no longer cancel a running capture, notifications from other audio engines are ignored, and selecting the current device does not reset it. Delayed keyboard events no longer cancel dictation while the microphone starts. A delayed Fn release still ends hold-to-talk. Added regression checks for both cases.

#### v1.3.3

Command switching retains its original listen-only observer, independently of the protected keyboard filter.

Includes the GitHub v1.3.3 tasks: per-model live status and working information/license buttons, starter dictionary entries, updated SF Symbols and larger dropdown arrows, an About label with the current version, and selection-or-full-field conversion using the configured shortcut. Existing user preferences and vocabulary are preserved.

Input safety fix: keyboard interception runs on a dedicated thread, never intercepts mouse clicks, and fails open when the UI heartbeat is stale. A system-disabled hook stays disabled until restart. Accessibility queries have short per-element timeouts; synchronous observer registrations on the main thread and the automatic startup permission prompt were removed. Regression tests simulate a blocked main thread without installing a real global hook. See [input safety](docs/input-safety.md).

#### v1.3.1

Unified IINA-inspired settings components, aligned headings, full-row navigation clicks, consistent dropdowns and switches, green permission statuses and dictionary examples. Selection conversion has a configurable, monospaced shortcut button. Dictation can use System default (initial setting) or a specific microphone without changing the system input. Layout correction starts with unambiguous three-letter fragments, supports title case and short words such as `ащщв → food`, and accommodates asynchronous selection updates and web-editor range APIs.

#### v1.3

Compact settings with separate Indicator, Dictation and Layout correction pages. Manual UI language, matching dot sliders, optional local EN/RU word correction during typing, and Control+Option+Space selection conversion. Speech model preparation overlaps recording to reduce the wait after release. Safari dictation uses the normal paste path with clipboard restoration. Auto correction starts disabled, excludes secure fields and common developer tools, and requires EN/RU macOS dictionaries and accessible selection ranges.

#### v1.2
Local multilingual dictation with Fn controls, optional Qwen text correction,
automatic Telegram chat formatting, dictionary, verified model downloads, an
animated floating bar and redesigned bilingual settings. Adds Microphone access.

#### v1.1
Updates archive and unregister legacy temporary `.app` backups so they cannot replace the application's name in Accessibility. Only the primary app bundle remains; backup copies are ZIP archives.

#### v1.0
Initial release: Command-key EN/RU switching, a configurable language indicator, a bilingual interface, menu bar controls, and settings.

### Author

Dima Arkatov · [dima@arkatov.com](mailto:dima@arkatov.com)

---

## Русский

Небольшое приложение macOS для переключения EN/RU клавишами Command, индикатора языка возле курсора, локальной диктовки и исправления раскладки. Написано на Swift.

### Возможности

- Короткое одиночное нажатие левого Command выбирает английский, правого — русский. Обычные сочетания клавиш сохраняются.
- Синяя точка возле курсора означает EN, красная — RU. Размер и вертикальное положение настраиваются с предпросмотром.
- Язык интерфейса выбирается в настройках и не зависит от раскладки.
- Меню в строке состояния: пауза, отображение точки, запуск при входе, настройки, разрешения и About.
- Назначаемое сочетание преобразует выделение, а без выделения — весь текст активного поля.
- Локальное обучение на отменах Cmd+Z запоминает нежелательные исправления как исключения. В Settings видны счётчики исправлений и отмен; обучение можно отключить и сбросить. История текста не сохраняется, исключения хранятся в виде хешей с индивидуальной солью.
- Автоисправление не меняет имена файлов в Finder и Save As; переключение Command в этих полях сохраняется.
- Настройки сохраняются автоматически. Окно закрывается крестиком или Cmd+W.

### Локальная диктовка

Включите **Диктовку** в настройках и загрузите модели (около 3,1 ГБ, хранятся в
Application Support отдельно от DMG). Нужны Apple Silicon и macOS 14 или новее.
Ревизии моделей закреплены, файлы проверяются по SHA-256. После загрузки
распознавание и исправление работают без интернета, аккаунта и API-ключа.

- Удерживайте **Fn**, чтобы говорить; отпустите для распознавания и вставки.
- **Fn+Space** включает/останавливает запись без удержания. **Esc** отменяет.
- **Control+Command+V** вставляет последний текст, хранящийся в памяти до выхода.
- Язык определяется независимо от раскладки; можно явно выбрать русский или английский.
- Whisper Large v3 Turbo распознаёт речь, Qwen3 4B исправляет орфографию,
  грамматику и пунктуацию. Словарь помогает сохранять термины. Корректор отключается.
- Режим чата автоматически включается в нативном Telegram: строчная буква в
  начале, без финальной точки. Запятые, вопросительные/восклицательные знаки и многоточие сохраняются.
- Плавающая панель реагирует на громкость и показывает этап обработки.
- При смене приложения, поля или выделения результат показывается для копирования;
  в защищённые поля вставка не выполняется.

Если Fn вызывает системное действие, выберите **System Settings → Keyboard →
Press 🌐 key to → Do Nothing**. Используется системный микрофон. Запись ограничена
двумя минутами. Тишина фильтруется, но модели могут ошибаться: проверяйте важные
имена и числа.

### Разрешения и приватность

Для переключения раскладки включите приложение в **System Settings → Privacy & Security → Input Monitoring**. Для точки возле курсора также требуется **Accessibility**.

Если поле Save As возвращает другую раскладку даже при закрытом CMD En-Ru, проверьте **System Settings → Keyboard → Text Input → Edit… → Automatically switch to a document’s input source**. Выключите эту опцию, если нужна единая раскладка для всех окон. Это настройка macOS; приложение не меняет её автоматически.

Приложение не ведёт журнал нажатий. При включённом исправлении раскладки во время набора читается до 64 единиц UTF-16 перед курсором; ручное преобразование читает выделение, а без него — весь текст активного поля (до 32768 единиц UTF-16). Если веб-редактор не поддерживает чтение диапазона, текст текущего поля (до 32768 единиц UTF-16) кратковременно читается для извлечения нужного фрагмента. Обработка локальная, без истории и отправки текста. Accessibility используется для определения позиции выделения и курсора и вставки диктовки в проверенное поле. При первой записи запрашивается **Microphone**. Аудио хранится в памяти, не записывается на диск и никуда не отправляется. Постоянной истории расшифровок нет; последний текст остаётся в памяти для повторной вставки до выхода. Словарь и настройки сохраняются локально. Для About доступ к Desktop не требуется. Нажатие на адрес автора открывает почтовое приложение.

Некоторые редакторы не сообщают координаты курсора; в них точка может отсутствовать или перемещаться с задержкой. При Secure Input переключение и индикатор могут быть недоступны. Цвет системного текстового курсора приложение не меняет.

### Установка перетаскиванием

Откройте DMG из Releases и перетащите **CMD En-Ru.app** на **Applications**. Перед заменой завершите работающее приложение. Запустите копию из Applications и при необходимости включите Input Monitoring и Accessibility.

### Сборка

Нужны Apple Silicon, macOS 14+, Xcode Command Line Tools и интернет для первой загрузки зависимостей. Swift-зависимости закреплены в `Package.resolved`. `build-native.sh` собирает фиксированную ревизию llama.cpp с Metal без внешних библиотек времени выполнения; изолированный CMake нужен только при сборке. Из корня репозитория выполните:

```sh
./build.sh
```

Скрипт собирает `CMD En-Ru.app`, создаёт иконки из исходного PNG, подписывает пакет локальной ad hoc подписью и запускает тесты. Сборка предназначена для архитектуры компьютера, на котором запускается компилятор. Пакет не имеет Developer ID-подписи и нотарификации Apple.

Custom Finder icon содержит метаданные, которые Git не сохраняет: после клонирования запустите сборку, чтобы восстановить его. Откройте готовое приложение и выдайте необходимые разрешения. После пересборки macOS может попросить выдать их повторно.

### Обновление из проекта

Сначала соберите и проверьте приложение в папке проекта, включая значок и версию в Finder. Создайте коммит и отправьте его в GitHub. Затем:

```sh
./install.sh
```

Скрипт проверяет чистоту и публикацию текущего коммита, сохраняет предыдущую установленную копию в ZIP, копирует готовое приложение в `/Applications/CMD En-Ru.app` и проверяет идентичность файлов и метаданных значка. При ошибке восстанавливает резервную копию. Отдельного установщика нет.

### Проверки

```sh
'CMD En-Ru.app/Contents/MacOS/CMD En-Ru' --self-test
'CMD En-Ru.app/Contents/MacOS/CMD En-Ru' --list
python3 verify-copy.py 'CMD En-Ru.app' '/Applications/CMD En-Ru.app'
```

### Версии

#### v1.4.4

Плавающая панель диктовки скрывается при полноэкранном просмотре и возвращается на рабочем столе.

#### v1.4.3

Вставка диктовки в активное поле, включая браузеры, использует обычный маршрут клавиатуры macOS.

#### v1.4.2

При зависании или прерывании распознавания можно начать новую диктовку без перезапуска приложения. В Telegram диктовка использует обычную команду вставки.

#### v1.4.1

В Диктовку добавлена опция **Убирать точку в одном предложении**, по умолчанию выключена. Удаляется только завершающая точка одного предложения; сохраняется пунктуация нескольких предложений, вопросы, восклицания, многоточия, числа, ссылки и инициалы. Режим чата сохраняет свои правила пунктуации. Отдельная опция **Короткие фразы со строчной буквы** форматирует 1–2 слова со строчной буквы и без точки, сохраняя имена из словаря, вопросительные и восклицательные знаки. Обе опции по умолчанию выключены.

#### v1.4.0

Ручной Command применяется до следующего символа; последующий ввод отменяет только повторы. Улучшено переключение Command в диалогах сохранения и при смене фокуса; ручной Command отменяет отложенное автоисправление. Сохраняются корректные префиксы `ассистент(а)` и `images`, а уменьшительные формы `котейка` и `медведик` больше не заменяются посторонними словами. Автоисправление не затрагивает поля имени файла.

В Codex диктовка вставляется обычной командой вставки для обновления веб-редактора вместо записи текста через Accessibility.

Добавлено локальное обучение на отменах Cmd+Z: ограниченные хешированные исключения, счётчики подтверждённых исправлений/отмен и сброс. Для каждой модели показывается фактически занимаемый размер на диске.

#### v1.3.5

Добавлено локальное исправление русской орфографии после пробела: `карова → корова`, `изза → из-за`, `изпод → из-под`, `понад → по-над`. Подсказки ранжируются по близости написания; неоднозначные варианты сохраняются. Дополнительные модели и зависимости не нужны.

Автоматическое исправление учитывает русские буквы на клавишах пунктуации EN: `jib,rf → ошибка`, `[kt, → хлеб`, `;bpym → жизнь`. Проверка обоих языков по словарям macOS сохранена; знаки без букв, смешанные алфавиты, почта и неизвестные преобразования не заменяются.

#### v1.3.4

Уведомления запуска микрофона больше не отменяют работающую запись; события других аудиодвижков игнорируются, повторный выбор текущего устройства не сбрасывает его. Запоздавшие события клавиатуры больше не отменяют диктовку при запуске микрофона. Отпускание Fn после задержки по-прежнему завершает запись. Добавлены проверки обоих сценариев.

#### v1.3.3

Для Command сохранён исходный наблюдатель без перехвата событий, независимый от защищённого фильтра клавиатуры.

Выполнены задачи v1.3.3: статусы работы каждой модели и кнопки информации/лицензий, начальные слова словаря, обновлённые SF Symbols и более крупные стрелки, версия рядом с About, преобразование выделения или всего активного поля назначенным сочетанием. Сохранены пользовательские настройки и словарь.

Исправление безопасности ввода: перехват клавиатуры вынесен в отдельный поток, не перехватывает мышь и пропускает ввод при задержке интерфейса. Отключённый системой перехват не включается повторно до перезапуска. Для элементов Accessibility заданы короткие тайм-ауты; убраны синхронная регистрация наблюдателей на главном потоке и автоматический запрос прав при запуске. Тесты имитируют зависание главного потока без установки глобального перехвата. Подробнее: [безопасность ввода](docs/input-safety.md).

#### v1.3.1

Единый стиль настроек по образцу IINA: выравнивание заголовков, кликабельная строка меню целиком, одинаковые списки и переключатели, зелёные статусы разрешений, примеры словаря диктовки. Сочетание преобразования выделения настраивается нажатием на кнопку с моноширинной подписью. Добавлен выбор микрофона: системный по умолчанию или конкретное устройство без изменения системного ввода. Исправление раскладки начинается с однозначных фрагментов от трёх букв, поддерживает начальную заглавную и короткие слова вроде `ащщв → food`. Учтены асинхронное выделение и альтернативные способы чтения текста веб-редакторов.

#### v1.3

Компактные настройки: отдельные разделы индикатора, диктовки и исправления раскладки. Ручной выбор языка интерфейса и одинаковые ползунки точек. Локальное исправление EN/RU во время набора и преобразование выделения по Control+Option+Space. Подготовка речевой модели начинается во время записи, сокращая ожидание после отпускания Fn. В Safari диктовка вставляется через обычную вставку с восстановлением буфера. Автоисправление выключено по умолчанию, исключает защищённые поля и распространённые инструменты разработки; нужны словари EN/RU macOS и доступное выделение.

#### v1.2
Локальная многоязычная диктовка с Fn, корректор Qwen, автоматический режим чата
для Telegram, словарь, проверка загрузок моделей, анимированная панель записи и
обновлённые двуязычные настройки. Добавлено разрешение Microphone.

#### v1.1
При обновлении старые временные резервные `.app` сохраняются в ZIP и удаляются из регистрации macOS, чтобы не подменять имя приложения в Accessibility. Остаётся только основной пакет приложения.

#### v1.0
Первый выпуск: переключение EN/RU клавишами Command, настраиваемый индикатор языка, двуязычный интерфейс, меню и настройки.

### Автор

Dima Arkatov / Дима Аркатов · [dima@arkatov.com](mailto:dima@arkatov.com)

## DMG packaging / Сборка DMG

```sh
./build-dmg.sh
```

Creates `dist/CMD-En-Ru-v{version}-macOS-arm64.dmg` with a Finder background and Applications shortcut. Build-only Python tools are pinned in `packaging/requirements.txt` and installed into the isolated `.local/dmg-tools` environment. They are not bundled with the app.

Создаёт DMG с фоном Finder и ссылкой на Applications. Python-инструменты используются только при сборке образа, устанавливаются в изолированное `.local/dmg-tools` и не входят в приложение. Образ сохраняется в `dist/`, временные копии — только во временной папке системы и удаляются после сборки.

## BB GitHub Issues plugin / Плагин BB GitHub Issues

The separate [GitHub Issues v0.1.0 plugin](plugins/bb-plugin-github-issues/README.md) adds an issue list, status filters and issue details to BB. It uses GitHub CLI authentication and does not require rebuilding the macOS utility.

Отдельный [плагин GitHub Issues v0.1.0](plugins/bb-plugin-github-issues/README.md) добавляет в BB список задач, фильтр статусов и просмотр описания. Использует авторизацию GitHub CLI; сборка приложения macOS для него не требуется.
