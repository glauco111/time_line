# Quem Veio Primeiro? (protótipo)

Multiplayer online (web, Android, iPhone) ou por rede local (só app). O modo online usa um broker MQTT público, só para testes.

## Rodar
1. Extraia a pasta e, dentro dela: `flutter create . --platforms=android,ios,web`
   (mantém o que já está em `lib/`; apague `test/widget_test.dart` se for criado).
2. Android: em `android/app/src/main/AndroidManifest.xml`, antes de `<application>`:
   `<uses-permission android:name="android.permission.INTERNET"/>`
3. iOS: em `ios/Runner/Info.plist`, adicione `NSLocalNetworkUsageDescription`
   com um texto explicando o uso da rede local.
4. `flutter pub get` e `flutter run`.

## Ainda falta
Reconexão, QR code para entrar, mais cartas (com datas revisadas), Bluetooth e um backend próprio para o modo online.
Se o anfitrião sair da sala, a partida acaba.
