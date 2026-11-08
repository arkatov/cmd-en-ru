# CMD En-Ru

[English](#english) · [Русский](#русский)

## English

A lightweight macOS app that switches between English and Russian with the Command keys and displays a language indicator near the text caret. Built with Swift, with optional on-device dictation.

### Features

- Tap Left Command alone for English or Right Command alone for Russian. Regular keyboard shortcuts are preserved.
- A blue dot means EN; a red dot means RU. Adjust its size and vertical position with a live size preview.
- The interface follows the active EN/RU keyboard layout automatically.
- Menu bar controls include pause, indicator visibility, launch at login, settings, permissions, and About.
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

The app does not record keystrokes or read surrounding text. Accessibility locates the selection and caret and inserts dictated text into the verified target. Dictation requests **Microphone** access on first use. Audio is held in memory and is not uploaded or saved. There is no persistent transcript history; the last transcript remains in memory for repeat insertion until quit. Dictionary entries and preferences are stored locally. About does not require Desktop access. Clicking the author's email opens your email app.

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

Небольшое приложение macOS для переключения раскладки клавишами Command и отображения языка возле текстового курсора. Написано на Swift; диктовка работает локально.

### Возможности

- Короткое одиночное нажатие левого Command выбирает английский, правого — русский. Обычные сочетания клавиш сохраняются.
- Синяя точка возле курсора означает EN, красная — RU. Размер и вертикальное положение настраиваются с предпросмотром.
- Интерфейс автоматически переключается между русским и английским вслед за раскладкой.
- Меню в строке состояния: пауза, отображение точки, запуск при входе, настройки, разрешения и About.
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

Приложение не сохраняет нажатия и не читает окружающий текст. Accessibility используется для определения позиции выделения и курсора и вставки диктовки в проверенное поле. При первой записи запрашивается **Microphone**. Аудио хранится в памяти, не записывается на диск и никуда не отправляется. Постоянной истории расшифровок нет; последний текст остаётся в памяти для повторной вставки до выхода. Словарь и настройки сохраняются локально. Для About доступ к Desktop не требуется. Нажатие на адрес автора открывает почтовое приложение.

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
