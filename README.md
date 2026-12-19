# STL Viewer (iOS)

Простое приложение на SwiftUI + SceneKit для просмотра STL-файлов (бинарных и ASCII).

## Возможности
- Открытие .stl через «Файлы», а также через «Открыть в…» из других приложений
- Вращение, зум и перемещение жестами
- Режим каркаса (wireframe), сетка-пол, выбор цвета модели
- Количество треугольников и габариты модели

## Сборка на Mac

1. Установите Xcode 15+ и XcodeGen: `brew install xcodegen`
2. В `project.yml` впишите свой `DEVELOPMENT_TEAM` и при желании поменяйте `PRODUCT_BUNDLE_IDENTIFIER`
3. В папке проекта выполните: `xcodegen generate`
4. Откройте `STLViewer.xcodeproj`, выберите устройство и нажмите Run

## Получение .ipa

В Xcode: Product → Archive → Distribute App → Ad Hoc / Development (или App Store Connect).
Либо из терминала:

```bash
xcodebuild -project STLViewer.xcodeproj -scheme STLViewer \
  -configuration Release -archivePath build/STLViewer.xcarchive archive

xcodebuild -exportArchive -archivePath build/STLViewer.xcarchive \
  -exportOptionsPlist ExportOptions.plist -exportPath build/ipa
```

`ExportOptions.plist` нужен с вашим `teamID` и методом (`development` или `ad-hoc`).

Для установки .ipa на устройство требуется подпись Apple Developer
(бесплатный аккаунт подходит для установки на свои устройства на 7 дней).

## Сборка .ipa через GitHub Actions (без Mac)

Workflow `.github/workflows/build-ipa.yml` собирает **неподписанный** `.ipa` на macOS-раннере.
После запуска (Actions → Build IPA → Run workflow) скачайте артефакт `STLViewer-ipa`.
Неподписанный .ipa ставится на устройство через AltStore, Sideloadly и т.п. — они подпишут его вашим Apple ID.
