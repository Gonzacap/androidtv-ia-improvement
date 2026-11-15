# Plan de optimización — Noblex Android TV 11

## 1. Objetivo

Optimizar mi {MARCA_TV} {{MODELO_TV}} de {{ANIO_TV}} mediante ADB por Wi-Fi para:
- Reducir anuncios, telemetría y recomendaciones de la pantalla de inicio.
- Desactivar aplicaciones preinstaladas innecesarias.
- Mejorar la fluidez percibida sin comprometer funciones del televisor.
- Sustituir el launcher original por FLauncher, si resulta compatible y seguro.

Explícame cada paso en lenguaje sencillo y de forma concisa. Ejecuta los comandos, verifica los resultados y registra todos los cambios.

## 2. Entorno

- Dispositivo: Noblex TV, año 2021.
- Sistema: Android TV 11 (por confirmar mediante ADB).
- IP: `{{IP_TV}}`
- Puerto ADB: `{{PUERTO_TV}}`
- Computadora: Windows, PowerShell.
- Aplicaciones que debo conservar: Stremio, Crunchyroll, Prime Video y YouTube.

La conexión ADB ya funciona. Comprueba primero `adb devices`; no reinstales ADB ni repitas la configuración si el dispositivo ya aparece como `device`.

## 3. Límites de seguridad

- Prohibido usar `pm uninstall`, root, desbloqueo del bootloader, ROM personalizada o restablecimiento de fábrica.
- Para desactivar paquetes, usa únicamente `pm disable-user --user 0`.
- No cambies nada sin identificar el paquete y justificar su función.
- No desactives componentes esenciales de Android, Google Play Services, Play Store, red, Wi-Fi, entradas HDMI/TV, mando, Bluetooth, teclado, configuración inicial ni servicios de actualización sin mi aprobación explícita.
- Conserva las aplicaciones que utilizo y sus dependencias.
- No asumas que los paquetes de TCL, Google TV u otros fabricantes existen en este Noblex.
- No ejecutes comandos destructivos, lotes de paquetes desconocidos ni cambios que puedan impedir la recuperación.
- Si un paquete es ambiguo o un cambio tiene riesgo significativo, detente y consúltame.

## 4. Fase A — Auditoría y copia de seguridad []

Antes de modificar el televisor, crea `tv-debloat` en el directorio de trabajo de Windows.

Guarda:
- `adb devices`
- `adb shell getprop`
- `adb shell pm list packages -f`
- `adb shell pm list packages -d`
- `adb shell settings list global`
- `adb shell settings list secure`
- `adb shell settings list system`
- `adb shell dumpsys meminfo`

Usa archivos separados y registra fecha, hora y errores. Protege los archivos que puedan contener identificadores o datos privados.

Crea `restore.ps1` desde el principio. Debe registrar cada cambio reversible y restaurar los paquetes deshabilitados y los ajustes modificados, sin sobrescribir cambios ajenos al trabajo.

Registra también los valores originales de las animaciones. No afirmes que existe una copia completa del sistema: estos archivos son una copia de la configuración y de las medidas consultadas mediante ADB.

## 5. Fase B — Identificación y propuesta []

Identifica el fabricante, modelo, versión, launcher activo y paquetes instalados.

Si el repositorio `Gathin23/cleanyourtv` contiene ejemplos relevantes, revísalos como referencia, nunca como una lista para ejecutar automáticamente.

Presenta una tabla con:
- Nombre del paquete.
- Función comprobada o probable.
- Motivo para conservarlo o desactivarlo.
- Riesgo: bajo, medio o alto.
- Método de reversión.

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
- Trabaja con un máximo de 3 paquetes por tarea.
- Ejecuta cada comando de modificación por separado.
- Registra inmediatamente el paquete, el comando, la salida y el procedimiento de reversión.
- Comprueba la conexión ADB y la pantalla de inicio después de cada tarea.
- Si aparece un fallo, revierte primero los cambios de esa tarea y verifica la recuperación antes de continuar.

No desactives el launcher original hasta que FLauncher esté instalado, seleccionado como inicio predeterminado y comprobado tras reiniciar.

## 7. Fase D — Launcher alternativo y anuncios []

Primero revisa el launcher propio de [Gathin23/cleanyourtv](https://github.com/Gathin23/cleanyourtv) y compáralo con FLauncher.

Consulta el perfil `noblex-shinjuku/` y su lista de paquetes como referencia. Verifica el modelo, firmware y paquetes reales del televisor antes de aplicar recomendaciones.

Compara compatibilidad, consumo de RAM, control remoto, botón Inicio, acceso a Ajustes y funcionamiento de Stremio, Crunchyroll, Prime Video y YouTube.

Comprueba las actividades `MAIN` y `HOME` y determina el método correcto para seleccionar el launcher predeterminado. No asumas que `cmd package set-home-activity` funciona en este firmware.

Instala primero el launcher elegido sin desactivar el original. Verifica navegación, botón Inicio y funcionamiento después de reiniciar.

Solo después de comprobarlo, propone deshabilitar el launcher original, identificando su paquete real. No deshabilites el asistente de configuración ni servicios esenciales por suposiciones.

Presenta los comandos y el método de reversión, y espera mi aprobación explícita antes de modificar el launcher predeterminado o desactivar paquetes.

Si el launcher alternativo falla, restaura el original inmediatamente.

## 8. Fase E — Rendimiento []

Registra los valores originales de:
- `window_animation_scale`
- `transition_animation_scale`
- `animator_duration_scale`

Propón reducir las animaciones a `0.5`, conservando los valores originales para poder restaurarlos.

No vacíes todas las cachés indiscriminadamente ni uses `pm trim-caches 999G` como optimización automática. Justifica cada acción por separado.

No prometas mejoras de RAM o velocidad sin mediciones comparables.

## 9. Fase F — Verificación []

Tras cada tarea y después del reinicio:
- Comprueba `adb devices`.
- Captura la pantalla de inicio con `adb exec-out screencap -p`.
- Revisa que FLauncher o el launcher elegido funciona.
- Comprueba la navegación básica y el acceso a Ajustes.
- Comprueba que las aplicaciones que utilizo siguen instaladas y se abren.
- Pídeme que compruebe personalmente sonido, mando, HDMI, antena, Bluetooth y teclado en pantalla cuando corresponda.

Una captura no demuestra que todas las funciones del televisor funcionen correctamente.

Repite las medidas de memoria en condiciones lo más parecidas posible a las iniciales. Explica las limitaciones de la comparación.

## 10. Registro y entrega []

Mantén estos archivos en `tv-debloat`:
- `DEBLOAT-LOG.md`: cambios, motivo, resultado y comando de reversión.
- `disabled.txt`: paquetes deshabilitados.
- `restore.ps1`: script de restauración.
- `before/`: auditoría y medidas iniciales.
- `after/`: auditoría y medidas finales.
- `screenshots/`: capturas de verificación.

El script debe:
1. Restaurar únicamente los cambios registrados.
2. Habilitar los paquetes que deshabilitó este procedimiento.
3. Restaurar los ajustes de animación a sus valores originales.
4. Mostrar errores sin continuar silenciosamente.
5. No eliminar archivos ni restablecer el televisor.

Entrega al final:
1. Tabla de medidas iniciales y finales.
2. Lista de paquetes modificados, con su función y riesgo.
3. Resultado de las pruebas.
4. Contenido de `restore.ps1` y comando para ejecutarlo.
5. Cambios pendientes de aprobación y limitaciones conocidas.

No declares el trabajo terminado si no has comprobado los resultados. Si una operación no puede ejecutarse o verificarse, indícalo expresamente.

## Orden de ejecución

Auditoría → propuesta → aprobación → cambios reversibles → FLauncher → optimización → reinicio y pruebas → informe final.

Empieza únicamente por la auditoría. No modifiques todavía el televisor.