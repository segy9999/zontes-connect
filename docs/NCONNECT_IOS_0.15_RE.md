# NConnect iOS 0.15.0 — IPA reverse notes

**Binary:** `vn.tftlink.nconnect` · CFBundleShortVersionString `0.15.0` · arm64 Mach-O  
**Environment:** No Cursor Cloud Mac was available. Unpacked and analyzed on Linux with `unzip`, `llvm-objdump`/`nm`, `radare2`, and string/Swift-type extraction. Full Hopper/Ghidra-style interactive decompile of every function was not available; type names, mangled methods, Bonjour services, and log/protocol strings are authoritative for wiring.

Artifacts under `docs/nconnect_re/`.

---

## 1) Stack (what the IPA actually uses)

| Layer | Types / strings |
|-------|-----------------|
| Zontes dash projection | `ZontesMeter` → `joinWifi` → `YunmoH264Link` / `CarbitLink` + `CarbitWire` |
| Carbit framing | `CarbitWire` (`json`, `u32`, `pxc`, `readPxc`, `media`, `field`) |
| H.264 to dash | `YunmoH264Link` (`encodeCmd`, `splitNals`, `extractSpsPps`, `stripSpsPps`, `rxLoop`) — also log `Yunmo :8200` |
| CarPlay wireless | `CarPlayLink` + embedded `NConnectAirPlayKit` (`AirPlayKitBridge`) |
| Maps for dash | `HybridGpuMap` (MapKit GPU), `GoogleTiles.render(view:night:)`, `VectorMap` / OpenFreeMap `https://tiles.openfreemap.org/planet`, VietMap/Amap |
| Destination UX | `comgooglemaps://?q=%.6f,%.6f&center=%.6f,%.6f&zoom=16`, Photon, Valhalla motorcycle |
| Gauge UI | `DashGauge` / `DashGaugeThemes` / `gauge_berlint_bg` (+ Vice/Spyx assets) |

Bonjour (Info.plist): `_myspin._tcp`, `_airplay._tcp`, `_raop._tcp`, `_carplay-ctrl._tcp`.  
Queries scheme: `comgooglemaps`. Background: `external-accessory`, `bluetooth-central`, `location`, `audio`.

---

## 2) Carbit / Yunmo opcodes (confirmed vs Flutter)

Log strings in the IPA name the same hex cmds our Dart constants already use:

| Hex (log) | Decimal | Our constant | Role |
|-----------|---------|--------------|------|
| `0x10750` | 67408 | `carbitNetCmd` | App handshake → expect `{"status":0}` |
| `0x10630` / `0x10631` | 67120 / 67121 | (time variants) | Clock sync 8-byte path |
| `0x10450` | 66640 | `carbitTimeCmd` | Time JSON / raw clock |
| `0x10010` | 65552 | phone intro | `supportH264IFrame`, `supportFunction`, RSA |
| `0x20020` | 131104 | `carbitMapJsonCmd` | Map JSON on CAR_DATA |
| `0x201D0` | 131536 | `carbitMapAskCmd` | Ask for frames / accessibility |
| `0x204b0` | 132272 | `carbitTireAskCmd` | Tire ask (`state` 1) |
| (+1) | 132273 | `carbitTireReplyCmd` | Tire reply |

Also: `supportSyncCorrectTime`, `enableAccessibility`, channels **CAR_DATA** / **CAR_CTRL**, QR  
`^(?:ID:)?CARBIT[0-9A-Fa-f]{12}$`, deep link `nconnect://wifi?action=1&ssid=`.

`CarbitLink` ctor: `dash`, `beatBoth`, `pauseOnLeave`, `passive`, `packageName`, `handlers` — same beat/control/media split as Android `CarbitLink`.

---

## 3) `ZontesMeter` flow

From mangled methods:

1. `start(location: LocationTracker)`  
2. `joinWifi` (infra Wi‑Fi from `CarbitQr`)  
3. Parallel paths: `startEyLinkBle` / `startEyLinkTcp` / `startKoveThinker` (other bikes)  
4. `call` → dash handshake  
5. `capture` / `captureJpeg` → compose map+gauge → encode  
6. Holds `yunmo: YunmoH264Link?`  
7. `resumeProjection` / `stop` / `ended`

This matches our Flutter path: QR → Wi‑Fi → TCP Carbit/H.264 → MapKit compose → VT H.264.

---

## 4) Maps (why the dash looks like Google)

NConnect does **not** embed Google Maps SDK for the dash framebuffer. It:

1. Prefers **`HybridGpuMap`** (`AppModel.hybridGpuMap`) — MapKit GPU with CPU fallback (`noteCpuFallback`).  
2. Optionally **`GoogleTiles.session(night:)` + `render(view:night:)`** — raster Google session tiles into `UIImage`.  
3. Fallback **`VectorMap`** from OpenFreeMap planet tiles.  
4. Phone destination UX opens **Google Maps app** via `comgooglemaps://`, then imports the share/URL; search = Photon; route attributes = Valhalla `motorcycle` (`NConnect-iOS/0.4 (motorcycle display app)`).

Zontes Connect iOS already mirrors the GPU path: `MKMapView` + `MKMapSnapshotter` `.standard`, traffic on, Photon + Valhalla + `comgooglemaps` destination screen.

---

## 5) CarPlay (AirPlay kit, not Apple CarPlay entitlement)

`CarPlayLink` API surface (from symbols):

- `ensure(width:height:navilite:)`  
- `start(width:height:navilite:preActive:)`  
- `triggerNow(preActive:)` / `reactivate(preActive:)` / `resetWiFiCache(preActive:)`  
- `wakeDongleAndTrigger` → `waitDongleApReady` → `pollDongleIpAndStart` → `launchReceiverAndTrigger`  
- `DisplayBox` with `AVSampleBufferDisplayLayer`  
- `CarPlayHomeCard` UI: Full screen / controls  
- `ScreenMirror.bridge: AirPlayKitBridge?`

`AirPlayKitBridge` ObjC: `startWithDeviceName:deviceId:enableAudio:includeLoopback:`, `stop`, `reannounce`, `refreshAddresses`, `mirrorSenderIP`, `isRunning`.

Home card labels in our app were aligned to this (Re-activate / Reset Wi‑Fi cache / Full screen / Connecting…).

---

## 6) What we already applied in Zontes Connect

- Carbit frame cmds + phone intro fields match IPA.  
- H.264 capture with centered gauges + MapKit street/traffic.  
- Google Maps destination (`comgooglemaps` + paste/share) + Photon + Valhalla.  
- CarPlay screen copy separated from شاشة العداد.  
- Gauge art (Vice / Berlint) from NConnect assets.  
- GPS speed fallback when telem is late.

---

## 7) Function bodies (radare2, arm64)

These are the frames recovered from the function bodies, not from names.

### `CarbitWire.pxc` / `readPxc` (`0x1001cc3f0` / `0x1001cc494`)

Little-endian, same layout our Dart `carbitFrame` already sends:

1. `u32` command
2. `u32` total length = payload + 16
3. `u32` command XOR length
4. `u32` zero
5. payload

`readPxc` reads 16 bytes, checks word2 == word0 XOR word1, rejects a length under 16 or over `0x400 << 12` (4 MiB), then reads the rest.

### `YunmoH264Link.encodeCmd` / `readCmd` (`0x1007ae720` / `0x1007af1e4`)

```
FE FE FE FE | cmd | lenHi | lenLo | (lenHi+lenLo) | payload | sum8
```

Length is big-endian, max `0x2800`. The last byte is the sum of every byte from `cmd` through the payload. The reader hunts the `FE FE FE FE` sync, refuses a command byte that is also `FE`, then checks that sum. Implemented in `lib/core/protocol/yunmo_frame.dart`.

### Ports inside `ZontesMeter`

- `tcpConnect(ip, 10930)` then `close` — a probe, used when a string contains `|slot=3`.
- `Sock.connect(host, 8200)` — the socket Yunmo keeps. Yunmo's own connect uses a 5 second timeout; the meter call site uses about 1.2 seconds.

Carbit control ports `10922` and `10920` sit in `CarbitLink`, which is the path the Flutter session already speaks. Yunmo `8200` is the second projection socket. The live session stays on Carbit until a dash answers on 8200.

## 8) Still open

- Which Zontes screen answers video on Carbit `10930` and which one stays on Yunmo `8200`. The meter probes both.
- The private URL inside `GoogleTiles.session`.
- AirPlay pairing (`CarPlayPairSetupHandler` / SRP6a). That is the wireless dongle, not the Zontes TFT frame.
