# NConnect 0.14.3 — Zontes (368E / E368)

مصدر Android: **`NConnect-0.14.3.apk`**  
الحزمة: **`vn.tftlink`** · واجهة **Jetpack Compose** · خرائط **MapLibre/Mapbox** native.

لـ **iOS 0.15.0 IPA** (Swift types، CarbitWire، YunmoH264، CarPlayLink، HybridGpuMap): انظر [`NCONNECT_IOS_0.15_RE.md`](./NCONNECT_IOS_0.15_RE.md) و`docs/nconnect_re/`.

---

## 1) مكوّنات Android ذات الصلة بـ Zontes

| كلاس | الدور (مستنتج) |
|------|----------------|
| `vn.tftlink.carbit.CarbitService` | خدمة ربط/بث Carbit |
| `vn.tftlink.StreamService` | بث الشاشة (مع MediaProjection) |
| `vn.tftlink.carbit.CarbitLink` | بروتوكول TCP + `startBeat(Socket, OutputStream)` |
| `vn.tftlink.carbit.MeterBikeWidget` / `BikeWidget` | ويدجت تحكم على الشاشة الرئيسية |
| `vn.tftlink.carbit.MeterRemoteReceiver` | أوامر عن بُعد (إشعار / BT) |
| `vn.tftlink.ui.QrScanActivity` | مسح QR الخريطة و QR التحكم |
| `vn.tftlink.zontes.ZontesWatchReceiver` | تكامل ساعة / إشعارات Zontes |
| `vn.tftlink.link.BikePresenceService` | حضور الدراجة / إعادة الاتصال |

مفاتيح تخزين داخل التطبيق: **`nconnect_zontes_config`**, **`nconnect_zontes_dvr`**, **`zontes_368g_v1`**, **`zontes_guide_seen`**.

---

## 2) مسار الخريطة على الشاشة (368E)

1. **QR الخريطة** على TFT الرئيسي → يُحلَّل كنموذج **`CarbitQr(ssid=…)`** (سلسلة في DEX).
2. الاتصال بـ Wi‑Fi **`ZT_…`**؛ انتظر **40–60 ث** بعد تشغيل الدراجة.
3. **لا تستخدم QR Android (Wi‑Fi Direct)** — NConnect يدعم مسار **QR iOS** (infra Wi‑Fi).
4. البث: **`Carbit / Yunmo H.264`** على **`TCP :10930`** (`Carbit :10930`, `Connection (:10930`).
5. التنفيذ: لقطة شاشة/ترميز → **`StreamService`** → **`CarbitLink`** → **`control$startBeat`** يرسل نبضات على الـ socket.
6. إطار Carbit نمط **`[type][len][token]`** (نص في DEX).

**ملاحظة 368E:** مذكور **`Zontes 368E`** مع 368G/K — نفس مسار Wi‑Fi + 10930. **لا** Unlock كوم (ذلك **`Zontes 368G V1`** + **`zontes_368g_v1`**).

---

## 3) أزرار الفتح / القفل / الشنطة / التانك

قناة **بلوتوث** منفصلة عن خريطة الـ Wi‑Fi. مش EyLink (`KTEY_` ده لدراجات تانية في نفس التطبيق).

من لوجات NConnect (`[Zontes xe]`):

1. QR من **SET › Setting › Information** (مش QR الخريطة).
2. التطبيق يقرأ **كود PKE (15 حرف)** و/أو **MCU**. لو الكود غريب: `Mã MCU lạ`.
3. يبني **token** (`Lỗi dựng token` لو فشل). المفتاح وقت البناء اسمه `ZONTES_KEY` ومش مكتوب كنص جاهز في الـ APK.
4. يبعت الطلب. لو الدراجة رفضت يحاول تاني. لو الدراجة كانت متوصلة بتطبيق المصنع يطلب **PIN من 6 أرقام**.

الأوامر اللي NConnect بيسجّل إنه بعتها:

| الزر | نص اللوج |
|------|----------|
| فتح | `Đã gửi lệnh Mở khoá xe Zontes` |
| قفل | `Đã gửi lệnh Khoá xe Zontes` |
| الشنطة (قفل الكرسي) | `Đã gửi lệnh Mở cốp yên` |
| التانك | `Đã gửi lệnh Mở nắp bình xăng` |

إيجاد الدراجة في المواقف مذكور في واجهة Zontes، مش في نفس سطر «Đã gửi lệnh».

---

## 3ب) صور العداد والأشكال (GTA وغيره)

NConnect بيرسم شاشة «العداد» على الموبايل ويبعتها للصورة على الـ TFT. شكل العداد الأصلي للسكوتر مش بيتبدل.

جوه الـ APK في `assets/gauge_themes/`:

| الملف | الشكل |
|--------|--------|
| `gauge_vice_bg.jpg` | GTA VI · Vice Glass |
| `gauge_spyx_anya.png` | SPY × FAMILY |
| `gauge_berlint_bg.jpg` | خلفية تانية من نفس المجموعة |

فيديوهات البداية (`intro_gtavi.ncv` و `intro_spyx.ncv` و `intro_mperf.ncv`) وملفات `boot_theme_*.fex` مش جوه الـ APK. التطبيق بيقول «تحميل حزمة الواجهة» وبيحط المعاينات تحت مسارات زي `zontes/preview_vice_full.jpg`.

صورتك أنت: نص في التطبيق بيوصف «صورتك مع خريطة صغيرة»، تسحبها وتغيّر الحجم والوضوح، وتختار الأرقام اللي تظهر. في 6 خانات أرقام حوالين العداد.

## 4) DVR (Zontes)

- نفس QR Wi‑Fi الخريطة (لا QR منفصل).
- عنوان مضمّن في التطبيق: **`http://192.168.3.1:7686`** (سلسلة صريحة في DEX).
- prefs: **`nconnect_zontes_dvr`**, سجلات **`[Zontes DVR]`**.
- تجريبي في واجهة الترجمة.

---

## 5) 368E مقابل 368G V1/V2

| | 368E | 368G V1 | 368G V2 |
|---|------|---------|---------|
| خريطة :10930 | نعم | نعم | نعم |
| أزرار كوم للخريطة | لا (تحكم من الهاتف/ويدجت/BT) | بعد Unlock | لا |
| Unlock واجهة City | لا | نعم | لا |
| اختيار في التطبيق | `Zontes 368E` | `zontes_368g_v1` | `368G V2 (2026+)` |

---

## 6) ما الذي تبنيه في Flutter (بدون نسخ APK)

```
QrScan → CarbitQr (ssid/password)
       → WifiConnect (ZT_…)
       → wait 60s
       → TcpClient(dashIp, 10930) + CarbitHandshake   ← Platform channel + H.264
Parallel: FlutterBluePlus + EyLink UUIDs + KTEY QR
Optional: HTTP 192.168.3.1:7686 (DVR)
```

- **Dart:** واجهة، QR، تخزين، حالة الاتصال، DVR HTTP إن كان JSON بسيط.
- **Kotlin (إلزامي للخريطة):** MediaProjection + encoder + `CarbitLink`/`startBeat` على 10930.

---

## 7) خطوة التحقق على الدراجة (NConnect فقط)

1. ثبّت NConnect 0.14.3، اختر **Zontes 368E**، امسح QR الخريطة (iOS).
2. Wireshark على Wi‑Fi `ZT_…`: تأكد اتصال الهاتف بـ **:10930** وبداية بايتات H.264/Carbit.
3. امسح QR **Information** (SET → Setting)، راقب BLE **aaa0/aaa4/aaa5**.
4. للـ DVR: بعد الاتصال جرّب **`192.168.3.1:7686`** من المتصفح أو سكربت.

لا حاجة لفك أي APK آخر — كل المراجع أعلاه من **NConnect-0.14.3** فقط.