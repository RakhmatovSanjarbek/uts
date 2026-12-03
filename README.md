# UTS Cargo Mobile App

UTS Cargo — Xitoydan O'zbekistonga buyurtma qilingan yuklarni kuzatish va UTS xizmatlaridan foydalanish uchun Flutter mobil ilovasi. Android va iOS uchun ishlab chiqilgan.

## Imkoniyatlar
- Foydalanuvchi akkaunti va profil ma'lumotlari.
- Yuklar bo'limi va yuk holatlarini ko'rish.
- UTS xizmatlari, reyslar va kalkulyator bo'limlari.
- Pinduoduo, Taobao va Alibaba marketplace'lariga oid ma'lumotlar.
- Xarita va geolokatsiya bilan ishlash.
- Rasm tanlash va yuklash.
- Firebase Cloud Messaging push-bildirishnomalari.
- Yordam, video va YouTube kontenti.
- O'zbek va rus tillaridagi interfeys.

## Texnologiyalar
Flutter, Dart, REST API (http), Firebase Core, Firebase Messaging, Shared Preferences, Geolocator, Flutter Map, Image Picker, Flutter SVG, Video Player, YouTube Player va URL Launcher.

## Tuzilma
- lib/main.dart — ilova va ekranlar
- lib/fcm_service.dart — push-bildirishnomalar
- lib/firebase_options.dart — Firebase platforma sozlamalari
- lib/uts_icons.dart — maxsus ikonlar
- assets/ — brending, shriftlar, marketplace rasmlari va SVG ikonlar

## Ishga tushirish
Talablar: Flutter SDK (Dart SDK pubspec.yaml talabiga mos), Android Studio yoki Xcode, Firebase konfiguratsiyasi.

```bash
git clone https://github.com/RakhmatovSanjarbek/uts.git
cd uts
flutter pub get
flutter run
```

iOS uchun ios papkasida pod install bajaring.

## Firebase
Loyihada Firebase Core va Firebase Messaging ishlatiladi. O'zingizning Firebase loyihangiz uchun Android va iOS konfiguratsiyalarini sozlang. Maxfiy service-account credential fayllarini ochiq repositoryga joylamang.

## Backend
UTS Cargo Backend: https://github.com/RakhmatovSanjarbek/ust-backend
