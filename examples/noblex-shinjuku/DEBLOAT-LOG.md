# Registro de optimización — Noblex Android TV

Dispositivo: `{{IP_TV}}:{{PUERTO_TV}}`. Toda modificación se anota aquí y en `changes.csv` (que lee `restore.ps1`).

> **Alcance de la copia:** `before/` contiene la configuración y las medidas que se pueden consultar por ADB
> (propiedades, lista de paquetes, ajustes global/secure/system, memoria, almacenamiento).
> **No es una copia completa del sistema** ni de los datos de las aplicaciones.
>
> **Privacidad:** `before/` y `after/` contienen identificadores (número de serie, `android_id`, dirección y nombre
> Bluetooth, cuentas de red). Las carpetas tienen permisos solo para `<usuario>` y SYSTEM. No las compartas.

## Estado inicial (antes de cualquier cambio)

Paquetes **ya deshabilitados antes de este trabajo** (no los tocamos y `restore.ps1` no los reactiva):
`com.google.android.marvin.talkback`, `com.google.android.youtube.tvmusic`, `com.google.android.videos`,
`com.google.android.play.games`, `com.netflix.ninja`.

Animaciones originales (global): `window_animation_scale=1.0`, `transition_animation_scale=1.0`,
`animator_duration_scale=1.0` (también en `before/animation-scales.json`).

---

## 2026-10-25 07:07–07:13 — Fase A: auditoría (solo lectura)

- Conexión verificada: `adb devices -l` → `{{IP_TV}}:{{PUERTO_TV}} device product:NoblexTV model:NoblexTV device:shinjuku`.
- `audit.ps1 -Stage before` ejecutado. 20 consultas guardadas en `before/` con fecha, hora, código de salida y stderr
  (`before/audit-log.txt`).
- Incidencias de la auditoría (no afectan al televisor):
  1. Primer intento: `icacls ... /T` dejó los archivos de `before/` sin permisos (las marcas `(OI)(CI)` no valen
     para archivos). Corregido con `icacls before\* /reset` (heredan de la carpeta protegida) y arreglado en el script.
  2. `19-focus.txt`: el filtro `grep` no encontró coincidencias (código 1). Se obtuvo el dato por otra vía:
     en ese momento estaba en primer plano `com.mediatek.wwtv.tvcenter` (TV/entradas).
  3. `20-diskstats.txt` se añadió después de la pasada principal (07:10).
- `restore.ps1` creado y probado con `-WhatIf` sobre un registro de prueba en una carpeta temporal: solo hizo
  lecturas por ADB; la lista de paquetes deshabilitados del televisor quedó igual.
- **Cambios en el televisor: ninguno.**
- Captura de pantalla inicial: **no tomada** (había una entrada de TV en pantalla; pendiente de tu indicación).

## 2026-10-25 07:21 — Aprobación del usuario

Aprobado: reinicio de referencia, animaciones a 0.5, tareas 1 y 2. Capturas de pantalla permitidas.
Respuestas: sin micrófono en el mando; no usa Chromecast ni el control desde el móvil; de las apps opcionales solo usa
Spotify (prescindible); Stremio reproduce con MX Player, sustituible por VLC.

## 2026-10-25 07:28–07:36 — Reinicio, medida de referencia, animaciones, tareas 1 y 2

- 07:28:40 `adb reboot` (aprobado). `sys.boot_completed=1` a los 65 s. Espera de 3 min tras el arranque y luego
  `audit.ps1 -Stage baseline` → `before/post-reboot/` (0 avisos). **Usar la misma espera en la medida final.**
- La captura inmediatamente posterior al arranque falló (`screencap` devuelve 1 mientras se muestra la entrada de TV,
  `com.mediatek.wwtv.tvcenter`). Con la pantalla de inicio funciona.
- Cambios #1–#3 (animaciones), #4–#6 (tarea 1) y #7–#9 (tarea 2): ver la tabla. Cada uno quedó verificado.
- `verify.ps1` después de la tarea 1 y de la tarea 2: ADB OK, Inicio abre `com.google.android.tvlauncher`, Ajustes se
  abre, y YouTube, Prime Video, Crunchyroll, Stremio y FLauncher siguen instaladas y habilitadas. Capturas en `screenshots/`.
- Notificaciones observadas (no causadas por los cambios): "Queda poco espacio" (sistema), "Se ha habilitado la consola en
  serie" (firmware; según Android afecta al rendimiento y solo se cambia desde el bootloader, **fuera de alcance**), y una
  alerta de seguridad de Google sobre el acceso de una app a la cuenta (el usuario debe revisarla).

## 2026-10-25 07:45 — Aprobación del usuario (B)

Aprobado: B (liberar espacio). Deshabilitar las apps no usadas (el usuario las desinstalará después), restringir Spotify en
segundo plano. VLC no se pudo instalar por falta de espacio: se instalará después. **MX Player se conserva** (Stremio lo usa).
El usuario modificó el punto 7 del plan: antes de A/tarea 3 hay que comparar el launcher de cleanyourtv con FLauncher.

## 2026-10-25 07:46–07:56 — B: apps no usadas, Spotify y caché de Stremio

- Añadido a `tvchange.ps1` y `restore.ps1` el tipo de cambio `appops` (registro y reversión).
- B1 (#10–#12): Twitch, Flow, Pluto TV. B2 (#13–#15): gestor de archivos, Downloader, MagisTV. `verify.ps1` OK tras cada tanda.
- #16: Spotify `RUN_ANY_IN_BACKGROUND` `default → ignore`. Verificado: Spotify se sigue abriendo.
- Caché de Stremio borrada desde Ajustes › Apps › Stremio › **Borrar caché** (solo caché; datos y sesión intactos). Se
  pulsó por coordenadas tras leer la pantalla con `uiautomator dump` y confirmar el texto del diálogo ("Stremio — Borrar
  caché"). Ajustes mostraba 349 MB de caché; `df /data` pasó de 207 620 K a 348 088 K libres (**+137 MB**). No es
  reversible ni necesita reversión (la caché se regenera); no figura en `changes.csv`.
- Nota: cuando el usuario desinstale las apps de B1/B2, sus filas en `changes.csv` deben pasar a `Status=uninstalled-by-user`
  para que `restore.ps1` no las marque como error.

## 2026-10-25 07:54–07:58 — Punto 7 del plan: comparación de launchers (sin cambios)

- FLauncher abierto como app (`am start`), **sin** cambiar el inicio predeterminado. v0.18.0, armeabi-v7a, minSdk 21.
  `dumpsys meminfo`: **73,5 MB PSS** (RSS 130 MB). Launcher original en segundo plano: 67,7 MB PSS (+12 MB en swap).
  FLauncher todavía muestra las apps deshabilitadas (Demo Now, E-Manual, Flow, Pluto, Twitch, MagisTV, File Manager).
  Captura: `screenshots/flauncher-prueba.png`.
- Launcher de cleanyourtv (`com.gathin.tvhome` v2.7) revisado leyendo el código fuente (sin ejecutar nada): no publica APK;
  hay que compilarlo (JDK 17+ y Android SDK 34). En este PC hay Java 21 y **no** hay Android SDK. Su script de instalación
  concede `WRITE_SECURE_SETTINGS` y `ACCESS_FINE_LOCATION`, puede activar servicios de accesibilidad, usa
  `cmd package set-home-activity` y deshabilita el launcher original por sí solo. No se ejecutaría el script: se harían
  los pasos a mano, con aprobación.

## Cambios aplicados

| # | Fecha y hora | Paquete / ajuste | Comando | Salida | Resultado | Reversión |
|---|--------------|------------------|---------|--------|-----------|-----------|
| 1 | 2026-10-25 07:33:11 | `window_animation_scale` | `settings put global window_animation_scale 0.5` |  | OK (1.0 -> 0.5) | `settings put global window_animation_scale 1.0` |
| 2 | 2026-10-25 07:33:16 | `transition_animation_scale` | `settings put global transition_animation_scale 0.5` |  | OK (1.0 -> 0.5) | `settings put global transition_animation_scale 1.0` |
| 3 | 2026-10-25 07:33:17 | `animator_duration_scale` | `settings put global animator_duration_scale 0.5` |  | OK (1.0 -> 0.5) | `settings put global animator_duration_scale 1.0` |
| 4 | 2026-10-25 07:33:23 | `fusion.android.tv.demo` | `pm disable-user --user 0 fusion.android.tv.demo` | Package fusion.android.tv.demo new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 fusion.android.tv.demo` |
| 5 | 2026-10-25 07:33:27 | `com.smartdevice.common.demonow` | `pm disable-user --user 0 com.smartdevice.common.demonow` | Package com.smartdevice.common.demonow new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 com.smartdevice.common.demonow` |
| 6 | 2026-10-25 07:33:31 | `com.Smartdevice.emanual` | `pm disable-user --user 0 com.Smartdevice.emanual` | Package com.Smartdevice.emanual new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 com.Smartdevice.emanual` |
| 7 | 2026-10-25 07:34:19 | `android.autoinstalls.config.skyworth` | `pm disable-user --user 0 android.autoinstalls.config.skyworth` | Package android.autoinstalls.config.skyworth new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 android.autoinstalls.config.skyworth` |
| 8 | 2026-10-25 07:34:23 | `com.google.android.feedback` | `pm disable-user --user 0 com.google.android.feedback` | Package com.google.android.feedback new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 com.google.android.feedback` |
| 9 | 2026-10-25 07:34:28 | `com.google.android.apps.nbu.smartconnect.tv` | `pm disable-user --user 0 com.google.android.apps.nbu.smartconnect.tv` | Package com.google.android.apps.nbu.smartconnect.tv new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 com.google.android.apps.nbu.smartconnect.tv` |
| 10 | 2026-10-25 07:51:20 | `tv.twitch.android.app` | `pm disable-user --user 0 tv.twitch.android.app` | Package tv.twitch.android.app new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 tv.twitch.android.app` |
| 11 | 2026-10-25 07:51:21 | `ar.com.flow.androidtv` | `pm disable-user --user 0 ar.com.flow.androidtv` | Package ar.com.flow.androidtv new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 ar.com.flow.androidtv` |
| 12 | 2026-10-25 07:51:23 | `tv.pluto.android` | `pm disable-user --user 0 tv.pluto.android` | Package tv.pluto.android new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 tv.pluto.android` |
| 13 | 2026-10-25 07:51:50 | `com.alphainventor.filemanager` | `pm disable-user --user 0 com.alphainventor.filemanager` | Package com.alphainventor.filemanager new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 com.alphainventor.filemanager` |
| 14 | 2026-10-25 07:51:55 | `com.esaba.downloader` | `pm disable-user --user 0 com.esaba.downloader` | Package com.esaba.downloader new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 com.esaba.downloader` |
| 15 | 2026-10-25 07:51:59 | `com.android.mgstv` | `pm disable-user --user 0 com.android.mgstv` | Package com.android.mgstv new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 com.android.mgstv` |
| 16 | 2026-10-25 07:52:23 | `com.spotify.tv.android` | `cmd appops set com.spotify.tv.android RUN_ANY_IN_BACKGROUND ignore` |  | OK (default -> ignore) | `cmd appops set com.spotify.tv.android RUN_ANY_IN_BACKGROUND default` |
| 17 | 2026-10-25 07:58:16 | `com.google.android.katniss` | `pm disable-user --user 0 com.google.android.katniss` | Package com.google.android.katniss new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 com.google.android.katniss` |
| 18 | 2026-10-25 07:58:21 | `com.google.android.apps.mediashell` | `pm disable-user --user 0 com.google.android.apps.mediashell` | Package com.google.android.apps.mediashell new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 com.google.android.apps.mediashell` |
| 19 | 2026-10-25 07:58:25 | `com.google.android.tv.remote.service` | `pm disable-user --user 0 com.google.android.tv.remote.service` | Package com.google.android.tv.remote.service new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 com.google.android.tv.remote.service` |
| 20 | 2026-10-25 07:59:03 | `HOME` | `cmd package set-home-activity --user 0 me.efesser.flauncher/.MainActivity` | Success | FALLO (código 0, HOME actual com.google.android.tvlauncher/.MainActivity) | `cmd package set-home-activity --user 0 com.google.android.tvlauncher/.MainActivity` |

> Nota #20: `set-home-activity` devolvió `Success` pero no tuvo efecto (HOME sigue resolviendo a `com.google.android.tvlauncher`, prioridad 2 frente a 0 de FLauncher). Fila marcada `failed-no-effect`. Tarea 4 (#17–#19) verificada con `verify.ps1`: todo OK.
| 21 | 2026-10-25 08:01:05 | `com.google.android.tvlauncher` | `pm disable-user --user 0 com.google.android.tvlauncher` | Package com.google.android.tvlauncher new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 com.google.android.tvlauncher` |

> Fase A (aprobado explícitamente): #21 deshabilitado `com.google.android.tvlauncher`; HOME resuelve a `me.efesser.flauncher/.MainActivity`. `verify.ps1` OK antes y después de reiniciar (arranque 65 s; el arranque en frío vuelve a la entrada de TV y luego Inicio abre FLauncher). YouTube, Prime Video, Crunchyroll y Stremio se abren. FLauncher sigue mostrando apps deshabilitadas (quedan inertes). Pendiente: pruebas manuales del usuario.

> 2026-10-25 08:2x — Revisión de estado: el usuario desinstaló Twitch, Flow, Pluto TV y MagisTV (#10–#12, #15 → `uninstalled-by-user`) e instaló VLC. Al vincular un dispositivo Bluetooth (08:09), algo del sistema volvió a habilitar `com.google.android.tvlauncher` (08:09:32) y `com.google.android.katniss` (08:09:58); el registro no indica quién. #17 y #21 → `reenabled-externally`. HOME vuelve a ser el launcher original.
| 22 | 2026-10-25 08:21:43 | `com.google.android.tvrecommendations` | `pm disable-user --user 0 com.google.android.tvrecommendations` | Package com.google.android.tvrecommendations new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 com.google.android.tvrecommendations` |
| 23 | 2026-10-25 12:12:18 | `com.google.android.katniss` | `pm disable-user --user 0 com.google.android.katniss` | Package com.google.android.katniss new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 com.google.android.katniss` |
| 24 | 2026-10-25 12:12:23 | `com.mxtech.videoplayer.ad` | `pm disable-user --user 0 com.mxtech.videoplayer.ad` | Package com.mxtech.videoplayer.ad new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 com.mxtech.videoplayer.ad` |

> #23 Asistente deshabilitado de nuevo y #24 MX Player (sustituido por VLC); `verify.ps1` OK. Gestor de archivos y Downloader ya estaban deshabilitados (#13, #14); el usuario los desinstalará. Revisado `samipuro/tv-launcher` (Cosy Home): proyecto personal para un Sony con Google TV/Android 12, sin APK, sin probar en otros televisores; su instalador deshabilita setupwraith (prohibido por el plan). No recomendado.
| 25 | 2026-10-25 12:31:53 | `com.google.android.tvlauncher` | `pm disable-user --user 0 com.google.android.tvlauncher` | Package com.google.android.tvlauncher new state: disabled-user | OK (verificado en pm list packages -d) | `pm enable --user 0 com.google.android.tvlauncher` |
| 26 | 2026-10-25 13:44:11 | `HOME` | `cmd package set-home-activity --user 0 me.efesser.flauncher/.MainActivity` | Success | OK (android/com.android.internal.app.ResolverActivity -> me.efesser.flauncher/.MainActivity) | `cmd package set-home-activity --user 0 android/com.android.internal.app.ResolverActivity` |

> #25 launcher original deshabilitado de nuevo (FLauncher como inicio, verificado). Compilado `com.gathin.tvhome` v2.7 (cleanyourtv v2.7.0, APK 487 KB) e instalado con `adb install` (reversión: desinstalarlo desde Ajustes › Apps). Medido como app abierta en primer plano: **53 MB PSS** frente a 73,5 MB de FLauncher (misma forma de medir). Al haber dos launchers, HOME mostraba el selector: #26 `set-home-activity` FLauncher (ahora sí funciona: misma prioridad), marcado `no-revert-needed`. Inicio abre FLauncher.
| 27 | 2026-10-25 14:13:20 | `HOME` | `cmd package set-home-activity --user 0 com.gathin.tvhome/.MainActivity` | Success | OK (me.efesser.flauncher/.MainActivity -> com.gathin.tvhome/.MainActivity) | `cmd package set-home-activity --user 0 me.efesser.flauncher/.MainActivity` |

> #27 HOME → `com.gathin.tvhome/.MainActivity` (aprobado). `verify.ps1` OK antes y después de reiniciar; YouTube, Prime Video, Crunchyroll y Stremio se abren. Reversión: `restore.ps1` (vuelve a FLauncher) o `cmd package set-home-activity --user 0 me.efesser.flauncher/.MainActivity`.
