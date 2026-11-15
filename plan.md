# Plan de optimización — {{MARCA_TV}} {{MODELO_TV}} Android TV

## 1. Objetivo

Optimizar mi {{MARCA_TV}} {{MODELO_TV}} de {{ANIO_TV}} mediante ADB por Wi-Fi para:
- Reducir anuncios, telemetría y recomendaciones de la pantalla de inicio.
- Desactivar aplicaciones preinstaladas innecesarias.
- Mejorar la fluidez percibida sin comprometer funciones del televisor.
- Sustituir el launcher original por un launcher alternativo (FLauncher, el APK de `tv-debloat/launcher/` u otro), si resulta compatible y seguro.

Explícame cada paso en lenguaje sencillo y de forma concisa. Ejecuta los comandos, verifica los resultados y registra todos los cambios.

## 2. Entorno

- Dispositivo: {{MARCA_TV}} {{MODELO_TV}}, año {{ANIO_TV}}.
- Sistema: Android TV (versión por confirmar mediante ADB).
- IP: `{{IP_TV}}`
- Puerto ADB: `{{PUERTO_TV}}`
- Computadora: Windows, PowerShell 5.1.
- Aplicaciones que debo conservar: {{APPS_A_CONSERVAR}}.

La conexión ADB ya funciona. Comprueba primero `adb devices`; no reinstales ADB ni repitas la configuración si el dispositivo ya aparece como `device`.
Los scripts de trabajo ya existen en `tv-debloat/` (no se crean de cero). La configuración se define en `config.psd1` (copiado desde `config.example.psd1`) y todos los datos generados por cada ejecución viven en `runs/<alias>-<yyyyMMdd>/`.

## 3. Límites de seguridad

- Prohibido usar `pm uninstall`, root, desbloqueo del bootloader, ROM personalizada o restablecimiento de fábrica.
- Para desactivar paquetes, usa únicamente `pm disable-user --user 0`.
- Deshabilitar una aplicación no libera su espacio de almacenamiento en disco; desinstalar aplicaciones de usuario debe hacerlo el usuario personalmente, nunca el agente.
- No cambies nada sin identificar el paquete y justificar su función.
- No desactives componentes esenciales de Android, Google Play Services, Play Store, red, Wi-Fi, entradas HDMI/TV, mando, Bluetooth, teclado, configuración inicial ni servicios de actualización sin mi aprobación explícita.
- Conserva las aplicaciones que utilizo ({{APPS_A_CONSERVAR}}) y sus dependencias.
- No asumas que los paquetes de otros fabricantes existen en este dispositivo.
- No ejecutes comandos destructivos, lotes de paquetes desconocidos ni cambios que puedan impedir la recuperación.
- Si un paquete es ambiguo o un cambio tiene riesgo significativo, detente y consúltame.

## 4. Fase A — Auditoría y copia de seguridad []

Antes de modificar el televisor, configura `config.psd1` con el alias y los parámetros del televisor.

Ejecuta la auditoría inicial de solo lectura mediante `tv-debloat/audit.ps1 -Stage before`.
Los resultados se guardarán en `runs/<alias>-<yyyyMMdd>/before/`, con permisos restringidos automáticamente al usuario actual y SYSTEM mediante `icacls`.

Guarda:
- `adb devices -l`
- `adb shell getprop`
- `adb shell pm list packages -f`
- `adb shell pm list packages -d`
- `adb shell settings list global`
- `adb shell settings list secure`
- `adb shell settings list system`
- `adb shell dumpsys meminfo`
- Paquetes del sistema, terceros, versiones, actividades HOME y LEANBACK_LAUNCHER, memoria `/proc/meminfo`, uptime, procesos y almacenamiento `df -h`.

Registra fecha, hora, códigos de salida y errores.
El script de reversión `tv-debloat/restore.ps1` ya está implementado y leerá `changes.csv` de la carpeta de ejecución.
Registra también los valores originales de las animaciones en `animation-scales.json`.
No afirmes que existe una copia completa del sistema: estos archivos son una copia de la configuración y de las medidas consultadas mediante ADB.

> **Aviso de medición:**
> Medir siempre tras reiniciar el televisor y esperando el mismo tiempo de estabilización (`BootSettleSeconds`, por ejemplo 180 segundos). Una medida con muchos días encendido no es comparable con una recién iniciada.

## 5. Fase B — Identificación y propuesta []

Identifica el fabricante real, modelo, versión de Android, launcher activo y paquetes instalados a partir de los datos de la auditoría.

Si el repositorio `cleanyourtv` o la carpeta `examples/` contiene perfiles del mismo modelo o firmware, revísalos como referencia, nunca como una lista para ejecutar automáticamente.

Presenta una propuesta estructurada en `runs/<alias>-<yyyyMMdd>/PROPUESTA.md` con una tabla que detalle:
- Nombre del paquete.
- Función comprobada o probable.
- Motivo para conservarlo o desactivarlo.
- Riesgo: bajo, medio o alto.
- Método de reversión (`restore.ps1` o comando específico).

Clasifica los paquetes en:
1. Publicidad, telemetría y recomendaciones.
2. Servicios prescindibles del fabricante.
3. Aplicaciones preinstaladas.
4. Aplicaciones y servicios que dependen de mis preferencias.
5. Componentes esenciales que deben conservarse.

Prioriza ajustes nativos de Android y del launcher antes de deshabilitar paquetes. No confundas eliminar recomendaciones con eliminar los servicios que mantienen la pantalla de inicio.

**Detente y espera mi aprobación antes de desactivar paquetes.**

## 6. Fase C — Cambios controlados []

Una vez aprobada la lista:
- Carga las funciones con dot-sourcing `. .\tv-debloat\tvchange.ps1`.
- Trabaja con un máximo de 3 paquetes por tarea.
- Ejecuta cada comando de modificación por separado (`Disable-TvPackage`, `Set-TvSetting`, `Set-TvAppOp`, `Set-TvHome`).
- Cada cambio se registra automáticamente en `changes.csv`, `disabled.txt` y `DEBLOAT-LOG.md` dentro de `runs/<alias>-<yyyyMMdd>/`.
- Comprueba la conexión ADB y la pantalla de inicio después de cada tarea ejecutando `tv-debloat/verify.ps1 -Tag <tarea>`.
- Si aparece un fallo, revierte primero los cambios de esa tarea con `restore.ps1` y verifica la recuperación antes de continuar.

> **Aviso sobre restricciones en segundo plano:**
> Una restricción `cmd appops set <paquete> RUN_ANY_IN_BACKGROUND ignore` no impide que una aplicación arranque al encender el televisor (recibe `BOOT_COMPLETED`), solo limita su ejecución continua posterior.

No desactives el launcher original hasta que el launcher alternativo esté instalado, seleccionado como inicio predeterminado y comprobado tras reiniciar.

## 7. Fase D — Launcher alternativo y anuncios []

Evalúa opciones de launcher alternativo: FLauncher, el APK compilado en `tv-debloat/launcher/` (CleanYourTV) u otra opción compatible.

Verifica en el televisor:
- Consumo de RAM (`dumpsys meminfo`).
- Respuesta del control remoto y botón Inicio (`KEYCODE_HOME`).
- Acceso a Ajustes (`android.settings.SETTINGS`).
- Funcionamiento de las aplicaciones a conservar ({{APPS_A_CONSERVAR}}).
- Actividades `MAIN` y `HOME` registradas.

Instala primero el launcher alternativo sin desactivar el original. Comprueba navegación, botón Inicio y funcionamiento tras reiniciar.

> **Avisos críticos sobre launchers y Bluetooth:**
> 1. `cmd package set-home-activity` puede responder `Success` y sin embargo no surtir efecto si el launcher original tiene mayor prioridad de intent (por ejemplo, prioridad 2 frente a 0). Es obligatorio verificar con `cmd package resolve-activity` y pulsando el botón Inicio. Si hay dos launchers de igual prioridad, la selección sí se aplica.
> 2. Si el valor original resuelto para HOME es `android/com.android.internal.app.ResolverActivity`, `tvchange.ps1` lo registrará automáticamente como `no-revert-needed` en `changes.csv`.
> 3. Al vincular o desvincular un dispositivo Bluetooth (o tras ciertas actualizaciones del sistema), Android puede reactivar automáticamente el launcher original y el Asistente de voz. Ejecuta `tv-debloat/status.ps1` después de cualquier vinculación para verificar si hubo reactivaciones externas.

Solo después de comprobar que el nuevo launcher responde correctamente, propón deshabilitar el launcher original identificando su paquete real. No deshabilites el asistente de configuración ni servicios esenciales por suposiciones.

Espera mi aprobación explícita antes de modificar el launcher predeterminado o desactivar el launcher original.
Si el launcher alternativo falla, restaura el original inmediatamente con `restore.ps1`.

## 8. Fase E — Rendimiento []

Registra los valores originales de las escalas de animación:
- `window_animation_scale`
- `transition_animation_scale`
- `animator_duration_scale`

Propón reducir las animaciones al valor objetivo de la configuración (`AnimationTarget`, normalmente `0.5`), usando `Set-TvSetting global <clave> 0.5 -Reason 'motivo'`.

> **Avisos sobre cachés y mediciones:**
> 1. En Android 11, la caché de una aplicación concreta no se puede vaciar mediante ADB sin borrar también sus datos de usuario. Si se requiere liberar espacio en una app pesada (por ejemplo, reproductores o centros multimedia), debe hacerse desde Ajustes > Aplicaciones > Borrar caché, inspeccionando la interfaz con `uiautomator dump` y comprobando el texto del diálogo antes de confirmar.
> 2. No vacíes todas las cachés indiscriminadamente ni uses `pm trim-caches 999G` como optimización automática.
> 3. No prometas mejoras de RAM o velocidad sin mediciones comparables tomadas bajo las mismas condiciones.

## 9. Fase F — Verificación []

Tras cada tarea y después de cada reinicio:
- Ejecuta `tv-debloat/verify.ps1 -Tag <etiqueta> [-LaunchApps]`.
- Comprueba `adb devices`.
- Captura la pantalla de inicio con `screencap`.
  > **Aviso sobre capturas:** `screencap` falla (código 1) si en pantalla se está mostrando la entrada de TV o HDMI. La captura debe realizarse siempre con el televisor en la pantalla de inicio (tras enviar `KEYCODE_HOME`).
- Revisa que el launcher elegido responde correctamente.
- Comprueba el acceso a Ajustes.
- Comprueba que las aplicaciones a conservar ({{APPS_A_CONSERVAR}}) siguen instaladas y se abren.
- Pídeme que compruebe personalmente sonido, mando, HDMI, antena, Bluetooth y teclado en pantalla cuando corresponda.
- Ejecuta `tv-debloat/status.ps1` para confirmar que ningún componente fue reactivado por el sistema.

Repite las medidas de auditoría tras el reinicio final mediante `tv-debloat/audit.ps1 -Stage after` tras esperar `BootSettleSeconds` segundos.
Compara las medidas con `tv-debloat/memsummary.ps1 -Dirs 'before\post-reboot', 'after' -RunDir runs\<alias>-<yyyyMMdd>`.

## 10. Registro y entrega []

Cada ejecución mantiene sus archivos en `runs/<alias>-<yyyyMMdd>/`:
- `config.psd1`: copia de la configuración aplicada.
- `changes.csv`: registro estructurado de cambios.
- `disabled.txt`: lista de paquetes deshabilitados.
- `DEBLOAT-LOG.md`: historial detallado de cambios, salidas y reversiones.
- `restore-log.txt`: registro de operaciones de restauración.
- `PROPUESTA.md`: propuesta técnica validada.
- `INFORME.md`: informe final de resultados.
- `before/`: auditoría previa y de referencia tras reinicio.
- `after/`: auditoría posterior a las modificaciones.
- `screenshots/`: capturas de pantalla de verificación.

El script de restauración (`tv-debloat/restore.ps1`):
1. Restaura únicamente los cambios registrados con `Status=applied`.
2. Habilita los paquetes deshabilitados por este procedimiento.
3. Restaura los ajustes y animaciones a sus valores originales.
4. Restaura el componente HOME y los permisos appops.
5. Permite simulación segura con `-WhatIf` (registrada como simulación en `restore-log.txt`).
6. Muestra errores sin continuar silenciosamente (salvo `-ContinueOnError`).
7. No elimina archivos ni restablece el televisor.

Entrega al final un informe `INFORME.md` en la carpeta de ejecución con:
1. Tabla comparativa de medidas de memoria y almacenamiento (`memsummary.ps1`).
2. Lista de paquetes modificados, su función y estado final.
3. Resultado de las verificaciones.
4. Comando para ejecutar la restauración (`restore.ps1 -RunDir runs\<alias>-<yyyyMMdd>`).
5. Limitaciones conocidas y tareas pendientes.

## Orden de ejecución

Auditoría inicial (`audit.ps1`) → propuesta (`PROPUESTA.md`) → aprobación → cambios reversibles en tandas (`tvchange.ps1`) → launcher alternativo → optimización de animaciones → reinicio, pruebas (`verify.ps1`, `status.ps1`) → auditoría final → informe (`INFORME.md`).

Empieza únicamente por la auditoría. No modifiques todavía el televisor.