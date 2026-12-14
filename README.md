# Android TV Debloat & Optimización

Herramientas y metodología para auditar, limpiar y optimizar cualquier televisor o dispositivo con Android TV mediante ADB por red local o cable, de forma segura, estructurada y 100 % reversible.

---

## Características

- **Sin modificaciones destructivas:** No usa `pm uninstall`, ni root, ni modificaciones del bootloader o ROM. Solo desactiva paquetes mediante `pm disable-user --user 0` y modifica ajustes reversibles con `settings put` y `cmd appops`.
- **Registro estricto e integral:** Cada cambio se guarda de inmediato con marca de tiempo, valor original, valor aplicado y comando de reversión en `changes.csv` y `DEBLOAT-LOG.md`.
- **Reversión en un comando:** `restore.ps1` lee `changes.csv` y deshace los cambios en orden inverso, respetando modificaciones externas posteriores salvo uso de `-Force`.
- **Aislamiento por ejecución:** Las medidas, registros y capturas de cada televisor quedan aislados en `runs/<alias>-<yyyyMMdd>/`, fuera del directorio de scripts y fuera del control de versiones (git).
- **Protección de privacidad:** Los datos de auditoría (`before/`, `after/`) y las capturas (`screenshots/`) reciben automáticamente permisos NTFS restringidos únicamente al usuario actual y SYSTEM (`icacls`).

---

## Requisitos

1. **Computadora con Windows** (Windows 10 / 11) con **Windows PowerShell 5.1**.
2. **Android Debug Bridge (`adb`)** instalado y accesible en el `PATH` del sistema.
3. **Dispositivo Android TV:**
   - Opciones de desarrollador habilitadas.
   - Depuración por USB y/o depuración por red activa.
   - Conexión por red (Wi-Fi/Ethernet) o cable USB confirmada con `adb devices`.

---

## Estructura del proyecto

```text
androidtv-ia-improvement/
├── .gitignore                   # Ignora runs/, config.psd1, before/, after/, screenshots/
├── README.md                    # Esta guía
├── plan.md                      # Plan genérico por fases con placeholders {{...}}
├── config.example.psd1          # Plantilla de configuración inicial
├── tv-debloat/                  # Scripts ejecutables de automatización
│   ├── lib/
│   │   └── common.ps1           # Módulo de funciones compartidas (ADB, rutas, UTF-8)
│   ├── audit.ps1                # Auditoría de solo lectura (before / baseline / after)
│   ├── tvchange.ps1             # Funciones con registro atómico para aplicar cambios
│   ├── restore.ps1              # Reversión controlada según changes.csv
│   ├── verify.ps1               # Verificación de inicio, ajustes, capturas y apps
│   ├── status.ps1               # Inspección de discrepancias y reactivaciones externas
│   ├── memsummary.ps1           # Resumen comparativo de memoria y almacenamiento
│   └── launcher/                # APK compilado de CleanYourTV + licencias
├── examples/                    # Ejemplos de referencia anonimizados
│   └── noblex-shinjuku/         # Ejemplo real (PROPUESTA.md, INFORME.md, DEBLOAT-LOG.md)
└── runs/                        # (En .gitignore) Carpetas de ejecución por televisor y fecha
    └── <alias>-<yyyyMMdd>/
        ├── config.psd1          # Copia de la configuración utilizada
        ├── changes.csv          # Registro tabular de cambios aplicados
        ├── disabled.txt         # Lista de paquetes deshabilitados
        ├── DEBLOAT-LOG.md       # Bitácora detallada
        ├── restore-log.txt      # Registro de restauraciones
        ├── PROPUESTA.md         # Propuesta clasificada por riesgo
        ├── INFORME.md           # Informe de resultados y medidas
        ├── before/              # Auditoría previa (permisos restringidos)
        ├── after/               # Auditoría posterior (permisos restringidos)
        └── screenshots/         # Capturas de verify.ps1 (permisos restringidos)
```

---

## Configuración inicial

1. Copia la plantilla de configuración en la raíz del repositorio:
   ```powershell
   Copy-Item config.example.psd1 config.psd1
   ```

2. Edita `config.psd1` con los datos de tu televisor:
   ```powershell
   @{
       Alias              = 'mi-tv'                 # Nombre de la carpeta de ejecución
       Ip                 = '192.168.1.100'         # IP del televisor
       Port               = 5555                    # Puerto ADB
       KeepApps           = @(                      # Apps del usuario que verify.ps1 comprueba y abre
           'com.google.android.youtube.tv',
           'com.netflix.ninja'
       )
       LauncherCandidates = @(                      # Launchers instalados (no se abren como app normal)
           'me.efesser.flauncher',
           'com.gathin.tvhome'
       )
       AnimationTarget    = '0.5'                   # Escala deseada de animaciones
       BootSettleSeconds  = 180                     # Segundos de espera tras encendido antes de medir
   }
   ```

---

## Prompt
```
Lee `plan.md` completo y sigue sus instrucciones para optimizar mi {{MARCA_TV}} {{MODELO_TV}} mediante ADB por Wi-Fi.

La conexión es `{{IP_TV}}:{{PUERTO_TV}}` y uso Windows PowerShell 5.1. Empieza por configurar `config.psd1` a partir de `config.example.psd1`, verificar la conexión y realizar la auditoría inicial descrita en la Fase A usando los scripts de `tv-debloat/`.

Los datos de la ejecución se guardan en `runs/<alias>-<fecha>/`. Después presenta el inventario de paquetes y una propuesta justificada.

**No desactives, instales ni modifiques nada en el televisor sin mi aprobación explícita de la propuesta.** Respeta todos los límites de seguridad, verifica los resultados y registra cada cambio.

Al terminar la auditoría, detente y espera mi aprobación antes de continuar.
```

---

## Flujo de trabajo

```text
[Prompt / Plan] ──> [Fase A: audit.ps1] ──> [Fase B: Propuesta] ──> [Aprobación del usuario]
                                                                            │
┌─────────────────────────── [Fase C: Cambios en tandas] <──────────────────┘
│   ├── tvchange.ps1 (Disable-TvPackage, Set-TvSetting, Set-TvAppOp, Set-TvHome)
│   └── verify.ps1 (Comprobación de inicio, captura de pantalla y apps)
│
└──> [Fase D: Launcher alternativo] ──> [Fase E: Animaciones] ──> [Fase F: Reinicio y Verificación]
         │
         └──> [audit.ps1 -Stage after] ──> [memsummary.ps1 / status.ps1] ──> [INFORME.md]
```

### Carpeta de ejecución
- `audit.ps1 -Stage before` **inicia** una ejecución nueva: `runs/<alias>-<fecha de hoy>/`.
- El resto de los scripts, sin `-RunDir`, **continúa** la ejecución más reciente del `Alias` de `config.psd1`, aunque se usen otro día. Cada script muestra la carpeta que usa.
- Para trabajar sobre otra ejecución, indica `-RunDir runs\<alias>-<yyyyMMdd>`.
- `restore.ps1` y `status.ps1` terminan con error si no encuentran `changes.csv`.

### 1. Auditoría inicial (Fase A)
Realiza una auditoría completa de solo lectura. No altera ningún parámetro en el televisor:
```powershell
powershell -ExecutionPolicy Bypass -File .\tv-debloat\audit.ps1 -Stage before
```
Si deseas tomar una medida base tras reiniciar (recomendado):
1. Reinicia el televisor (`adb reboot`).
2. Espera el tiempo de estabilización (`BootSettleSeconds`, e.g. 3 minutos).
3. Ejecuta:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\tv-debloat\audit.ps1 -Stage baseline
   ```

### 2. Elaboración y aprobación de propuesta (Fase B)
Revisa los archivos generados en `runs/<alias>-<yyyyMMdd>/before/` y consulta ejemplos en `examples/`. Redacta la propuesta en `PROPUESTA.md` clasificando los paquetes por riesgo y funcionalidad. **Espera la aprobación explícita del usuario antes de aplicar cambios.**

### 3. Aplicación de cambios en tandas (Fase C)
Carga el entorno de modificación interactivo mediante dot-sourcing:
```powershell
. .\tv-debloat\tvchange.ps1
```
Aplica como máximo 3 paquetes por tanda:
```powershell
Disable-TvPackage com.ejemplo.telemetria -Reason 'Publicidad innecesaria'
Set-TvSetting global window_animation_scale 0.5 -Reason 'Mayor agilidad'
Set-TvAppOp com.ejemplo.app RUN_ANY_IN_BACKGROUND ignore -Reason 'Evitar consumo en reposo'
```
Verifica el sistema tras cada tanda:
```powershell
powershell -ExecutionPolicy Bypass -File .\tv-debloat\verify.ps1 -Tag tanda1
```

### 4. Sustitución de launcher (Fase D)
Instala primero el launcher alternativo (FLauncher, o el APK disponible en `tv-debloat/launcher/`). Comprueba que responde correctamente al botón Inicio antes de deshabilitar el launcher del fabricante.
```powershell
Set-TvHome me.efesser.flauncher/.MainActivity -Reason 'Launcher ligero'
```

### 5. Detección de reactivaciones externas
Si vinculas un dispositivo Bluetooth o notas un cambio inesperado, comprueba si el sistema operativo reactivó componentes:
```powershell
powershell -ExecutionPolicy Bypass -File .\tv-debloat\status.ps1
```

### 6. Verificación final y resumen de memoria (Fase F)
Tras reiniciar el televisor y esperar el tiempo de estabilización:
```powershell
powershell -ExecutionPolicy Bypass -File .\tv-debloat\verify.ps1 -Tag final -LaunchApps
powershell -ExecutionPolicy Bypass -File .\tv-debloat\audit.ps1 -Stage after
powershell -ExecutionPolicy Bypass -File .\tv-debloat\memsummary.ps1 -Dirs 'before\post-reboot, after' -RunDir runs\<alias>-<yyyyMMdd>
```

---

## Cómo restaurar el televisor

Para revertir los cambios registrados en `changes.csv`:

1. **Simulación previa (-WhatIf):**
   Muestra las acciones que se ejecutarían sin aplicar nada:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\tv-debloat\restore.ps1 -RunDir runs\<alias>-<yyyyMMdd> -WhatIf
   ```

2. **Restauración efectiva:**
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\tv-debloat\restore.ps1 -RunDir runs\<alias>-<yyyyMMdd>
   ```

3. **Opciones adicionales:**
   - `-ContinueOnError`: no se detiene ante el primer fallo y procesa todos los cambios posibles.
   - `-Force`: restaura ajustes o valores HOME incluso si fueron modificados externamente tras la optimización.

---

## Privacidad y seguridad de los datos

- Las carpetas `before/` y `after/` contienen volcados de propiedades (`getprop`) y ajustes del sistema (`settings`) que incluyen datos confidenciales (direcciones MAC Bluetooth/Wi-Fi, número de serie, `android_id`, cuentas de correo sincronizadas).
- Las capturas de `screenshots/` pueden mostrar contenido personal (perfiles, historial, recomendaciones).
- `audit.ps1` y `verify.ps1` aplican restricciones mediante `icacls` para que únicamente tu usuario de Windows y el usuario local `SYSTEM` tengan acceso de lectura y escritura.
- Las carpetas `runs/` y el archivo `config.psd1` están ignorados en `.gitignore`.
- **Nunca subas a repositorios públicos ni compartas carpetas de auditoría sin anonimizar previamente.**
