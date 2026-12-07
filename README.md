# Zontes Connect (مشروع تجريبي)

تطبيق Flutter موجّه **لدراجات Zontes فقط**، مستوحى من سلوك **NConnect** (ليس fork لأي تطبيق مصنع).

## مرجع البروتوكول (NConnect فقط)

تحليل **`NConnect-0.14.3.apk`** (`vn.tftlink`):

→ [`docs/NCONNECT_ZONTES_368E.md`](docs/NCONNECT_ZONTES_368E.md)

ثوابت في الكود: `lib/core/protocol/nconnect_constants.dart`

**368E:** Wi‑Fi `ZT_…` + **TCP :10930** (Carbit H.264) + BLE **EyLink/KTEY** + DVR **`192.168.3.1:7686`**.

## المتطلبات

1. [Flutter SDK](https://docs.flutter.dev/get-started/install/windows)
2. Android Studio (لـ Platform Channel البث لاحقاً)

## البداية

```bash
cd zontes_connect
flutter create . --project-name zontes_connect
flutter pub get
flutter run
```

## هيكل الكود

```
lib/
  core/protocol/     # واجهات + nconnect_constants.dart
  features/          # QR، رحلة، تحكم، Unlock 368G V1
```

## الخطة

التنفيذ على مراحل في [`docs/PLAN.md`](docs/PLAN.md).

النسخة الأولى (Android + 368E): QR و Wi‑Fi، ثم بث **:10930**، ثم أمر بلوتوث واحد. DVR و iPhone بعد ما الصورة تثبت على الشاشة.