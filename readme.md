<div align="center">
  <img src="Assets/ReadmeIcon.png" width="104" height="104" alt="Иконка CMD En-Ru Light">
  <h1>CMD En-Ru Light</h1>
  <p><strong>Две раскладки. Две клавиши.</strong></p>
  <p>Левый Command — английская раскладка. Правый — русская.</p>
  <p><a href="https://github.com/arkatov/cmd-en-ru/releases/latest">Скачать для macOS</a> · v1.0.2</p>
</div>

![Левый Command включает английскую раскладку, правый — русскую.](Assets/Keyboard.png)

Чтобы переключить раскладку, нажмите и отпустите нужную клавишу Command. Сочетания с Command работают как обычно. Статус переключения доступен в меню приложения.

## Установка

1. Скачайте универсальный DMG, откройте его и перетащите приложение в **Applications**.
2. Добавьте английскую и русскую раскладки в **System Settings → Keyboard → Text Input → Edit**.
3. Откройте приложение, разрешите **Input Monitoring** в **System Settings → Privacy & Security** и перезапустите приложение.

Поддерживаются Mac с Intel на macOS 10.15 или новее и Mac с Apple Silicon на macOS 11 или новее. Приложение подписано ad hoc.

## Сборка из исходников

На Mac с Xcode Command Line Tools запустите `./build.sh`. Скрипт собирает приложение, проверяет подпись и запускает встроенный тест. Команда `./build-dmg.sh` создаёт установочный образ и файл контрольной суммы SHA-256 в `dist/`.

## Автор

[Dima Arkatov](https://github.com/arkatov)
