# Informe final — Noblex Android TV (2026-10-25)

Equipo: Noblex `NoblexTV` / `shinjuku` (Skyworth, MediaTek m5621), Android TV 11, ~907 MB de RAM. ADB `{{IP_TV}}:{{PUERTO_TV}}`.

## 1. Medidas iniciales y finales

Las dos medidas comparables se tomaron **3 minutos después de reiniciar**. "Inicial (8 días encendido)" no es comparable: se incluye solo como referencia.

| Medida | Inicial (8 días encendido) | **Inicial tras reiniciar** | **Final tras reiniciar** |
|---|---|---|---|
| MemAvailable | 216 MB | **235 MB** | **334 MB** (+99 MB) |
| RAM usada (dumpsys) | 929 MB | 572 MB | 493 MB (−79 MB) |
| ZRAM en uso | 182 MB | 96 MB | 51 MB |
| Estado de memoria (Android) | critical | normal | normal |
| `/data` libre | 214 MB | 220 MB | **1,6 GB** |
| Animaciones | 1.0 | 1.0 | 0.5 |

Qué explica la diferencia, según los procesos tras el arranque:
- Ya no arrancan solas Pluto TV (unos 107 MB entre sus dos procesos), Flow (22 MB), el Asistente (24 MB) ni Chromecast (22 MB).
- El espacio libre viene sobre todo de las apps que desinstalaste (MagisTV 895 MB, Flow, Pluto, Twitch) y de la caché de Stremio (+137 MB).

**Limitaciones de la comparación:**
- Es una sola medida de cada lado, y Android reparte la memoria de forma variable.
- Entre ambas medidas también cambiaron otras cosas: apps desinstaladas por ti, VLC instalado y otro launcher.
- Tómalo como una tendencia, no como una cifra exacta.
- No medí la velocidad ni la fluidez.

## 2. Cambios realizados (todos reversibles; detalle en `changes.csv` y `DEBLOAT-LOG.md`)

| # | Paquete / ajuste | Función | Riesgo | Estado |
|---|---|---|---|---|
| 1–3 | Animaciones de ventana, transición y duración | Velocidad de las animaciones | Bajo | 1.0 → 0.5 |
| 4 | `fusion.android.tv.demo` | Demo de tienda Skyworth (arrancaba al encender) | Bajo | Deshabilitado |
| 5 | `com.smartdevice.common.demonow` | App "Demo Now" | Bajo | Deshabilitado |
| 6 | `com.Smartdevice.emanual` | Manual en pantalla | Bajo | Deshabilitado |
| 7 | `android.autoinstalls.config.skyworth` | Autoinstalación de apps promocionadas | Bajo | Deshabilitado |
| 8 | `com.google.android.feedback` | Envío de informes a Google | Bajo | Deshabilitado |
| 9 | `com.google.android.apps.nbu.smartconnect.tv` | Servicio de datos de Google en segundo plano | Bajo | Deshabilitado |
| 10–12, 15 | Twitch, Flow, Pluto TV, MagisTV | Apps no usadas | Bajo | Deshabilitadas y luego **desinstaladas por ti** |
| 13–14 | Gestor de archivos, Downloader | Apps no usadas | Bajo | Deshabilitadas (pendiente de que las desinstales) |
| 16 | Spotify `RUN_ANY_IN_BACKGROUND` | Ejecución en segundo plano | Bajo | `default → ignore` |
| 17/23 | `com.google.android.katniss` | Asistente / voz (el mando no tiene micrófono) | Medio | Deshabilitado (el sistema lo reactivó una vez) |
| 18 | `com.google.android.apps.mediashell` | Chromecast | Medio | Deshabilitado |
| 19 | `com.google.android.tv.remote.service` | Control desde el móvil | Bajo | Deshabilitado |
| 21/25 | `com.google.android.tvlauncher` | Launcher original | Medio | Deshabilitado (el sistema lo reactivó una vez) |
| 22 | `com.google.android.tvrecommendations` | Recomendaciones | Bajo | Deshabilitado |
| 24 | `com.mxtech.videoplayer.ad` | MX Player (sustituido por VLC) | Bajo | Deshabilitado |
| 27 | Inicio predeterminado | Launcher de cleanyourtv `com.gathin.tvhome` v2.7, compilado desde el código e instalado | Medio | Activo; FLauncher queda de respaldo |
| — | Caché de Stremio | Borrada desde Ajustes (+137 MB) | Bajo | No necesita reversión |

Ya estaban deshabilitados antes de empezar, y no se tocaron: TalkBack, YouTube Music, Google TV/Videos, Play Juegos y Netflix.

## 3. Resultado de las pruebas (`verify.ps1`, tras cada tanda y tras cada reinicio)

- ADB conectado, el botón Inicio abre el launcher elegido (con captura), Ajustes se abre.
- YouTube, Prime Video, Crunchyroll y Stremio siguen instaladas y **se abren** tras reiniciar.
- Spotify se abre con la restricción de segundo plano.
- Comprobado por ti: el protector de pantalla funciona. **Pendiente que compruebes:** sonido, botón Entradas (HDMI y antena), Bluetooth y teclado en pantalla con el nuevo launcher.
- Una captura no demuestra que todas las funciones del televisor sean correctas.

## 4. Restauración

Simulación (no cambia nada) y restauración real:

```powershell
cd tv-debloat
powershell -ExecutionPolicy Bypass -File .\restore.ps1 -WhatIf
powershell -ExecutionPolicy Bypass -File .\restore.ps1
```

Qué hace el script:
- Vuelve a habilitar solo los paquetes que se deshabilitaron en este trabajo.
- Restaura las animaciones a 1.0, el permiso de segundo plano de Spotify y el inicio predeterminado.
- No toca lo que otra persona haya cambiado después, se detiene ante el primer error y nunca desinstala ni restablece el televisor.
- Las apps que desinstalaste no se pueden restaurar con el script: hay que reinstalarlas desde Play Store.

## 5. Pendiente y limitaciones conocidas

- **Bluetooth:** al vincular un dispositivo, el sistema reactivó el launcher original y el Asistente. Si vuelve a pasar, hay que deshabilitarlos de nuevo y volver a fijar el inicio.
- **Spotify:** sigue arrancando al encender el televisor (14 MB). La restricción solo evita que siga activo después.
- **Notificación "consola en serie habilitada":** es del firmware y Android dice que afecta al rendimiento. No se puede cambiar por ADB.
- **Alerta de seguridad de Google** ("Code Blocks" con acceso a tu cuenta): revísala en tu cuenta de Google.
- **No se tocaron:** Backdrop (es tu protector de pantalla), el personalizador de Skyworth, `com.mediatek.testpq`, el actualizador del mando y el calendario.
- **Pendiente:** desinstalar el gestor de archivos y Downloader.
- **Copia de seguridad:** `before/` y `after/` son una copia de la configuración consultable por ADB, no una copia completa del sistema. Contienen identificadores: no las compartas.
- **En el PC quedaron:** el Android SDK (`<directorio-sdk>`) y el código del launcher (`<directorio-fuente>`). Puedes borrarlos si no vas a recompilar.
