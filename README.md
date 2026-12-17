# Deezer Amoled for iOS

Порт Android-плеера на SwiftUI. В этой версии есть локальная офлайн-медиатека, импорт аудио через Files, поиск по названию/исполнителю/альбому, альбомы и исполнители, избранное, личные плейлисты, очередь воспроизведения, скорость, shuffle/repeat, таймер сна, русский и английский языки, тёмный AMOLED-интерфейс и системные кнопки управления музыкой на экране блокировки.

Это перенос основной версии, а не всех Android-настроек один в один. В этот пакет пока не вошли видео-обложки и синхронные тексты из соседних файлов, кроссфейд и выравнивание громкости, правка тегов, ручная сортировка, резервные копии и смена значка.

Аудиофайлы копируются в контейнер приложения. Это позволяет воспроизводить их офлайн и не терять доступ после закрытия Files. Сборка из Codemagic в этом репозитории неподписанная: AltStore Classic подпишет IPA вашим Apple ID при установке. Бесплатная подпись AltStore действует ограниченное время и требует периодического обновления через AltServer.

## Как обновить проект через GitHub сайт

1. Скачайте ZIP-пакет с этой папкой и распакуйте его на компьютере.
2. Откройте репозиторий GitHub и перейдите на вкладку **Code**.
3. Нажмите **Add file → Upload files**.
4. Перетащите из распакованной папки все файлы верхнего уровня: `App.swift`, `PlayerStore.swift`, `Views.swift`, `project.yml`, `codemagic.yaml`, `README.md`. Разрешите заменить одноимённые старые файлы.
5. Нажмите **Commit changes** и сохраните изменения в ветку `main`.

## Как собрать IPA через Codemagic сайт

После отправки файлов в `main` workflow запускается автоматически. Если этого не произошло:

1. Откройте приложение `ios-player-by-yniko` в Codemagic.
2. Убедитесь, что выбрана ветка `main` и найден `codemagic.yaml`. При необходимости нажмите **Check for configuration file**.
3. Нажмите **Start new build**, выберите ветку `main` и workflow **Deezer Amoled iOS**, затем **Start new build**.
4. Откройте завершённую сборку и скачайте `DeezerAmoled-unsigned.ipa` в секции **Artifacts**.
5. Передайте IPA на iPhone, откройте AltStore Classic → **My Apps** → **+** и выберите IPA. AltStore подпишет его бесплатным Apple ID.

## Локальная сборка на Mac

Нужны macOS, Xcode и XcodeGen. Из корня этой папки выполните:

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project DeezerAmoled.xcodeproj -scheme DeezerAmoled -configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO build
```

Для установки на iPhone понадобится подпись; для AltStore Classic её выполняет AltStore при установке.
