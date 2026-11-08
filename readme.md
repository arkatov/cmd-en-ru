# CMD En-Ru

[English](#english) · [Русский](#русский)

## English

A lightweight macOS app that switches between English and Russian with the Command keys and displays a language indicator near the text caret. Built with Swift, without third-party libraries.

### Features

- Tap Left Command alone for English or Right Command alone for Russian. Regular keyboard shortcuts are preserved.
- A blue dot means EN; a red dot means RU. Adjust its size and vertical position with a live size preview.
- The interface follows the active EN/RU keyboard layout automatically.
- Menu bar controls include pause, indicator visibility, launch at login, settings, permissions, and About.
- Settings are saved automatically. Close the window with the close button or Cmd+W.

### Permissions and privacy

Enable **System Settings → Privacy & Security → Input Monitoring** for layout switching. The caret indicator also requires **Accessibility**.

The app does not record keystrokes or read the text being entered. Accessibility is used to locate the selection and caret. About does not require Desktop access. Clicking the author's email opens your email app.

Some editors do not expose caret coordinates: the indicator may be unavailable or follow with a delay. Secure Input may prevent switching and indicator updates. The app does not recolor the system caret.

### Drag-and-drop installation

Open the DMG from Releases, double-click **CMD En-Ru.app**, and choose **Install / Update**. The installed copy closes and the new version opens automatically. Alternatively, quit the running app and drag it onto Applications. Enable Input Monitoring and Accessibility if requested.

### Build

Requires macOS and Xcode Command Line Tools. From the repository root:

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

Launch the app from the DMG and choose Install / Update to close the installed copy, replace it, and reopen it. Settings are preserved; failed replacements restore the previous copy. Applications must be writable. Drag-and-drop remains available.

#### v1.1
Updates archive and unregister legacy temporary `.app` backups so they cannot replace the application's name in Accessibility. Only the primary app bundle remains; backup copies are ZIP archives.

#### v1.0
Initial public release: Command-key EN/RU switching, a configurable language indicator, a bilingual interface, menu bar controls, and settings.

### Author

Dima Arkatov · [dima@arkatov.com](mailto:dima@arkatov.com)

---

## Русский

Небольшое приложение macOS для переключения раскладки клавишами Command и отображения языка возле текстового курсора. Написано на Swift без сторонних библиотек.

### Возможности

- Короткое одиночное нажатие левого Command выбирает английский, правого — русский. Обычные сочетания клавиш сохраняются.
- Синяя точка возле курсора означает EN, красная — RU. Размер и вертикальное положение настраиваются с предпросмотром.
- Интерфейс автоматически переключается между русским и английским вслед за раскладкой.
- Меню в строке состояния: пауза, отображение точки, запуск при входе, настройки, разрешения и About.
- Настройки сохраняются автоматически. Окно закрывается крестиком или Cmd+W.

### Разрешения и приватность

Для переключения раскладки включите приложение в **System Settings → Privacy & Security → Input Monitoring**. Для точки возле курсора также требуется **Accessibility**.

Приложение не сохраняет нажатия и не читает содержимое вводимого текста. Accessibility используется для определения позиции выделения и курсора. Для About доступ к Desktop не требуется. Нажатие на адрес автора открывает почтовое приложение.

Некоторые редакторы не сообщают координаты курсора; в них точка может отсутствовать или перемещаться с задержкой. При Secure Input переключение и индикатор могут быть недоступны. Цвет системного текстового курсора приложение не меняет.

### Установка перетаскиванием

Откройте DMG из Releases, запустите **CMD En-Ru.app** двойным нажатием и выберите **Установить / Обновить**. Прежняя копия закроется, новая откроется автоматически. Либо завершите работающую программу и перетащите её на Applications. При необходимости включите Input Monitoring и Accessibility.

### Сборка

Нужны macOS и Xcode Command Line Tools. Из корня репозитория выполните:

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

Запустите приложение из DMG и нажмите Install / Update: установленная копия завершится, обновится и откроется снова. Настройки сохраняются; при ошибке замены восстанавливается прежняя копия. Нужна запись в Applications. Перетаскивание также доступно.

#### v1.1
При обновлении старые временные резервные `.app` сохраняются в ZIP и удаляются из регистрации macOS, чтобы не подменять имя приложения в Accessibility. Остаётся только основной пакет приложения.

#### v1.0
Первый публичный выпуск: переключение EN/RU клавишами Command, настраиваемый индикатор языка, двуязычный интерфейс, меню и настройки.

### Автор

Dima Arkatov / Дима Аркатов · [dima@arkatov.com](mailto:dima@arkatov.com)

## DMG packaging / Сборка DMG

```sh
./build-dmg.sh
```

Creates `dist/CMD-En-Ru-v{version}-macOS-arm64.dmg` with a Finder background and Applications shortcut. Build-only Python tools are pinned in `packaging/requirements.txt` and installed into the isolated `.local/dmg-tools` environment. They are not bundled with the app.

Создаёт DMG с фоном Finder и ссылкой на Applications. Python-инструменты используются только при сборке образа, устанавливаются в изолированное `.local/dmg-tools` и не входят в приложение. Образ сохраняется в `dist/`, временные копии — только во временной папке системы и удаляются после сборки.
