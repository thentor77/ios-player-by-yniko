Сборка (нужен Mac с Xcode, iOS 16+):
1. Xcode → New Project → iOS App, интерфейс SwiftUI, имя DeezerAmoled.
2. Удалите созданные ContentView.swift и DeezerAmoledApp.swift, перетащите в проект три .swift файла.
3. Signing & Capabilities → + Background Modes → «Audio, AirPlay, and Picture in Picture».
4. Вкладка Info: добавьте «Application supports iTunes file sharing» = YES
   и «Supports opening documents in place» = YES.
5. Выберите свой iPhone, укажите Team и нажмите Run.
Музыка добавляется кнопкой «+» из приложения «Файлы».
