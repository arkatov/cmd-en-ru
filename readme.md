<div align="center">
  <img src="Assets/ReadmeIcon.png" width="104" height="104" alt="Иконка CMD En-Ru Light">
  <h1>CMD En-Ru Light</h1>
  <p><strong>Две раскладки. Две клавиши.</strong></p>
  <p>Левый ⌘ — английский. Правый ⌘ — русский.</p>
  <p><a href="https://github.com/arkatov/cmd-en-ru/releases">Скачать для macOS</a> · v1.0</p>
</div>

![Схема клавиатуры с двумя клавишами Command. Левая переключает на EN, правая — на RU.](Assets/Keyboard.svg)

Нажмите и отпустите нужную клавишу ⌘. Раскладка меняется сразу, а привычные сочетания с ⌘ работают как обычно. Значок в строке меню показывает, включено ли переключение.

## Установка

1. Скачайте универсальный DMG из [Releases](https://github.com/arkatov/cmd-en-ru/releases) и перетащите приложение в **Applications**.
2. Добавьте английскую и русскую раскладки в **System Settings → Keyboard → Text Input → Edit**.
3. Откройте приложение, разрешите **Input Monitoring** в **System Settings → Privacy & Security** и перезапустите его. Статус переключения доступен в меню приложения.

Требуется macOS 10.15 или новее. Сборка поддерживает Intel и Apple Silicon. Приложение подписано ad hoc.

## Сборка из исходников

На Mac с Xcode Command Line Tools выполните `./build.sh`. Скрипт создаёт приложение в `dist/`, проверяет подпись и запускает встроенный тест жестов. Команда `./build-dmg.sh` создаёт DMG и файл контрольной суммы.

## English

Tap Left Command for English and Right Command for Russian. Standard Command shortcuts are preserved. Add both input sources in **System Settings → Keyboard**, drag the app from the universal DMG into **Applications**, and grant **Input Monitoring** in **Privacy & Security**. Restart the app after granting access. Requires macOS 10.15 or later on Intel or Apple Silicon.

Run `./build.sh` to build and test the app or `./build-dmg.sh` to package it.
