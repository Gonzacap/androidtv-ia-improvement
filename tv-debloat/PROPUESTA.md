# Propuesta — Noblex Android TV (pendiente de aprobación)

## Identificación (comprobada por ADB)

| Dato | Valor |
|------|-------|
| Marca / fabricante real | Noblex / **Skyworth** (ODM), `ro.com.google.clientidbase=android-skyworth-odm-tv` |
| Modelo / dispositivo | `NoblexTV` / `shinjuku`, plataforma MediaTek (MStar) `m5621`, 32 bits (`armeabi-v7a`) |
| Sistema | Android TV **11** (SDK 30), compilación `RTO9.230812.001`, parche de seguridad 2023-09-01 |
| Launcher activo | `com.google.android.tvlauncher` (Android TV clásico, **no** Google TV) |
| Launchers HOME disponibles | `com.google.android.tvlauncher`, **`me.efesser.flauncher` (ya instalado, v366)**, `com.android.tv.settings/.system.FallbackHome` |
| RAM | 907 MB (`ro.config.low_ram=true`). Android informa estado **critical**: 221 MB disponibles, 186 MB de ZRAM en uso |
| Almacenamiento `/data` | **96 % lleno: 214 MB libres** de 4,2 GB |
| Tiempo encendido | 8 días sin reiniciar. Carga media ≈ 96, que la referencia atribuye a hilos del driver MStar en estado D (no lo he verificado) |

Referencia consultada (sin ejecutar nada): `Gathin23/cleanyourtv/examples/noblex-shinjuku/debloat.txt`, del **mismo
modelo y firmware**. Cada paquete se comprobó en este televisor: existencia, proceso activo y arranque al encender.

## Principales hallazgos

1. **El almacenamiento casi lleno es probablemente lo que más ralentiza el televisor.** Con menos de un 5 % libre, Android
   y la tienda Play funcionan peor. Los más grandes son Stremio (908 MB, **302 MB de caché**) y `com.android.mgstv`
   (895 MB: 851 MB de datos, APK instalado fuera de Play Store).
2. **La RAM es muy limitada.** El mayor consumidor es el servidor de Stremio en segundo plano (199 MB PSS), seguido
   del Asistente (`katniss`, ≈60 MB), Chromecast (25 MB), recomendaciones (18 MB), Spotify (20 MB) y la demo de tienda.
3. FLauncher ya está instalado y responde a HOME, así que la Fase D será más sencilla.

## Clasificación de paquetes

Reversión de cualquier paquete deshabilitado: `adb -s {{YOUR_TV_IP}}:{{PUERTO_TV}} shell pm enable --user 0 <paquete>` o `restore.ps1`.
"Proceso" = en ejecución durante la auditoría; "Arranque" = recibe `BOOT_COMPLETED`.

### 1. Publicidad, telemetría y recomendaciones

| Paquete | Función | Motivo | Riesgo | Propuesta |
|---------|---------|--------|--------|-----------|
| `fusion.android.tv.demo` | Servicio de demo para tiendas (Skyworth). Proceso 20 MB RSS, arranque | Inútil en casa y ocupa RAM | Bajo | Deshabilitar (tarea 1) |
| `com.google.android.feedback` | Envío de informes de fallos/comentarios a Google | Telemetría; sin proceso | Bajo | Deshabilitar (tarea 2) |
| `com.google.android.apps.nbu.smartconnect.tv` | Servicio de datos en segundo plano de Google (función probable, no documentada). Arranque | Arranca solo, no aporta función visible | Bajo | Deshabilitar (tarea 2) |
| `com.google.android.tvrecommendations` | Filas de recomendaciones y "Play Next" del launcher original; escucha notificaciones. Proceso 18 MB PSS, arranque | Fuente de las recomendaciones; FLauncher no lo usa | Bajo | Deshabilitar **después** de verificar FLauncher (tarea 3) |

### 2. Servicios prescindibles del fabricante

| Paquete | Función | Motivo | Riesgo | Propuesta |
|---------|---------|--------|--------|-----------|
| `com.smartdevice.common.demonow` | App "Demo Now" de tienda | Inútil en casa | Bajo | Deshabilitar (tarea 1) |
| `com.Smartdevice.emanual` | Manual en pantalla | Prescindible | Bajo | Deshabilitar (tarea 1) |
| `android.autoinstalls.config.skyworth` | Configuración de Play Auto Installs (apps preinstaladas) | Puede reinstalar apps promocionadas | Bajo | Deshabilitar (tarea 2) |
| `com.smartdevice.leanbacklauncher.customizer` | Personalización Skyworth del launcher original. Proceso 4 MB PSS | Quita los iconos Entradas/Wi-Fi del launcher original | Bajo con FLauncher | Deshabilitar **después** de verificar FLauncher (tarea 3) |
| `com.mediatek.testpq` | Herramienta de prueba de calidad de imagen. Arranque | Es la única `com.mediatek.*` que la referencia considera prescindible | **Medio** (pila de imagen MediaTek) | Opcional; el beneficio es pequeño |
| `com.airoha.ble.ota` | Actualizador de firmware del mando | **Servicio de actualización**: sin proceso, beneficio casi nulo | Medio | **Conservar** |
| `com.mstar.android.tv.disclaimercustomization` | Aviso legal de la configuración inicial | Relacionado con la configuración inicial; sin proceso | Medio | **Conservar** |

### 3. Aplicaciones preinstaladas

| Paquete | Función | Motivo | Riesgo | Propuesta |
|---------|---------|--------|--------|-----------|
| `com.google.android.backdrop` | Protector de pantalla "Ambiente" (descarga fotos). 88 MB en disco | Primero cambiar el protector en Ajustes (nativo) | Bajo | Cambiar el ajuste; deshabilitar después es opcional (tarea 3) |
| `com.android.providers.calendar`, `com.google.android.syncadapters.calendar` | Calendario y su sincronización. Arranque, sin proceso | Beneficio mínimo; algunas apps consultan el calendario | Bajo/medio | No por ahora |
| `com.android.printspooler`, `com.android.deskclock` | Impresión, reloj | Sin proceso ni beneficio medible | Bajo | No tocar |

### 4. Dependen de tus preferencias (necesito tu respuesta)

| Paquete | Función | Si no lo usas | Riesgo |
|---------|---------|---------------|--------|
| `com.google.android.katniss` | Asistente de Google / búsqueda por voz. 2 procesos ≈60 MB PSS, arranque | Deshabilitar: es la mayor ganancia de RAM entre los del sistema. **El botón del micrófono dejaría de funcionar** | Medio |
| `com.google.android.apps.mediashell` | Chromecast integrado (enviar desde el móvil). 25 MB PSS, arranque | Deshabilitar | Medio |
| `com.google.android.tv.remote.service` | Control desde la app Google TV del móvil. 7 MB | Conservar salvo que no la uses | Bajo |
| `com.spotify.tv.android` | Spotify. Proceso 20 MB, arranque | Deshabilitar o desinstalar tú desde Ajustes | Bajo |
| `tv.twitch.android.app`, `ar.com.flow.androidtv` (Flow), `tv.pluto.android` (Pluto TV) | Apps de streaming; arrancan al encender | Deshabilitar o desinstalar tú desde Ajustes | Bajo |
| `com.mxtech.videoplayer.ad` (MX Player) | Reproductor; **Stremio puede usarlo como reproductor externo** | Conservar si Stremio lo usa | Bajo |
| `com.alphainventor.filemanager`, `com.esaba.downloader` | Gestor de archivos, Downloader | A tu criterio | Bajo |
| `com.android.mgstv` | App de IPTV instalada **fuera de Play Store**. 895 MB | Si no la usas, desinstalarla tú desde Ajustes liberaría ~0,9 GB | Bajo |

Restricción de segundo plano (opcional, reversible): `cmd appops set <paquete> RUN_ANY_IN_BACKGROUND ignore` impide que las
apps de streaming queden activas al salir de ellas. La referencia midió +30–60 MB disponibles. **No lo aplicaría a Stremio si
usas MX Player como reproductor externo**: el servidor de Stremio debe seguir funcionando mientras reproduce otra app. Antes
añadiría a `restore.ps1` la reversión (`... allow`).

### 5. Componentes esenciales que se conservan

`android`, `com.android.systemui`, `com.android.tv.settings` (+ overlays), `com.android.providers.*` (salvo calendario, ver arriba),
`com.android.bluetooth`, `com.android.networkstack.*`, `com.android.wifi.resources`, `com.google.android.packageinstaller`, `com.google.android.permissioncontroller`, `com.google.android.ext.services`,
`com.google.android.gms`, `com.google.android.gsf`, `com.android.vending`, `com.google.android.webview`,
`com.google.android.inputmethod.latin` (teclado), `com.google.android.tts`, `com.google.android.tungsten.setupwraith`,
`com.google.android.partnersetup`, `com.google.android.onetimeinitializer`, `com.google.android.sss.authbridge`,
`com.google.android.tv.frameworkpackagestubs`, **todas las `com.mediatek.*`** (TV, HDMI, sintonizador, red, reproductor USB,
`partner.netflix`), `mtktvapi.agent`, `mediatek.factorymenu.ui`, `com.coocaa.factory`, `com.airoha.ble.ota`,
`com.android.dreams.basic`, overlays `*.rro*`.
Tus apps: YouTube (`com.google.android.youtube.tv`), Prime Video (`com.amazon.amazonvideo.livingroom`),
Crunchyroll (`com.crunchyroll.crunchyroid`), Stremio (`com.stremio.one`), FLauncher.
`com.google.android.tvlauncher` **se conserva** hasta que FLauncher esté verificado tras reiniciar (aprobación aparte).

## Ajustes nativos primero (sin deshabilitar paquetes)

| # | Acción | Cómo | Reversión |
|---|--------|------|-----------|
| N1 | Animaciones 1.0 → 0.5 (las 3) | `settings put global ... 0.5`, anotado en `changes.csv` | `restore.ps1` → 1.0 |
| N2 | Protector de pantalla: "Ambiente" → apagar pantalla o "Colores" | Tú, en Ajustes › Preferencias del dispositivo › Protector de pantalla | El mismo menú |
| N3 | Desactivar "Uso y diagnóstico" y la personalización de anuncios | Tú, en Ajustes › Preferencias del dispositivo › Uso y diagnóstico / Anuncios (los guarda Google Play Services, no ADB) | El mismo menú |
| N4 | Borrar **solo la caché** de Stremio (≈300 MB). No borra datos ni la sesión | Tú, en Ajustes › Apps › Stremio › Borrar caché, o yo con aprobación | No hace falta: la caché se regenera |
| N5 | Reinicio de referencia antes de medir | `adb reboot` (con tu aprobación). Lleva 8 días encendido; sin esto la comparación de memoria no sería justa | — |

## Orden propuesto (máximo 3 paquetes por tarea, verificando después de cada una)

0. N5 reinicio + medida de memoria de referencia → N1 animaciones.
1. Tarea 1: `fusion.android.tv.demo`, `com.smartdevice.common.demonow`, `com.Smartdevice.emanual`.
2. Tarea 2: `android.autoinstalls.config.skyworth`, `com.google.android.feedback`, `com.google.android.apps.nbu.smartconnect.tv`.
3. Fase D: FLauncher como inicio, reinicio y verificación.
4. Tarea 3: `com.google.android.tvrecommendations`, `com.smartdevice.leanbacklauncher.customizer`, `com.google.android.backdrop`.
5. Tarea 4 (según tus respuestas): `katniss`, `mediashell`, apps que no uses, y `testpq` si lo apruebas.
6. Propuesta aparte: deshabilitar `com.google.android.tvlauncher`.
7. Medida final, reinicio y pruebas.

No prometo mejoras concretas de RAM o velocidad: las mediré antes y después en condiciones parecidas.
