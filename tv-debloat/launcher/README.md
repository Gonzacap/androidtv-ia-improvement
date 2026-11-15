# Launcher opcional: cleanyourtv TV Home

APK ya compilado del launcher de [Gathin23/cleanyourtv](https://github.com/Gathin23/cleanyourtv), para instalarlo sin tener que preparar el Android SDK.

| Dato | Valor |
|---|---|
| Archivo | `cleanyourtv-tvhome-v2.7.0.apk` (487 KB) |
| Paquete / actividad | `com.gathin.tvhome` / `com.gathin.tvhome/.MainActivity` |
| Origen | Etiqueta `v2.7.0` de cleanyourtv, carpeta `launcher/`, compilado con `gradlew assembleRelease` sin cambios en el código |
| Requisitos | Android 8.0 (API 26) o superior. Es Java sin código nativo: funciona en ARM de 32 y 64 bits |
| Firma | Clave de depuración del PC donde se compiló. Para instalar otra compilación encima, primero hay que desinstalar esta |
| SHA-256 | Ver `SHA256SUMS.txt` |
| Probado en | Noblex `shinjuku`, Android TV 11 (53 MB de RAM frente a 73,5 MB de FLauncher, medido como app en primer plano) |
| Licencias | MIT (`LICENSE-cleanyourtv.txt`); fuente Outfit bajo OFL 1.1 (`FONT-LICENSE-OFL.txt`) |

## Instalación (sin el script del proyecto original)

```powershell
# 1. Comprobar la huella
Get-FileHash .\cleanyourtv-tvhome-v2.7.0.apk -Algorithm SHA256

# 2. Instalar sin cambiar todavía el inicio
adb -s <IP>:<PUERTO> install -r .\cleanyourtv-tvhome-v2.7.0.apk

# 3. Ver qué launchers responden a HOME y cuál es el actual
adb -s <IP>:<PUERTO> shell cmd package query-activities --brief -a android.intent.action.MAIN -c android.intent.category.HOME
adb -s <IP>:<PUERTO> shell cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME
```

4. Fijarlo como inicio:

```powershell
adb -s <IP>:<PUERTO> shell cmd package set-home-activity --user 0 com.gathin.tvhome/.MainActivity
```

Si el launcher original tiene más prioridad (en el Noblex, 2 frente a 0), Android ignora ese comando aunque responda `Success`. En ese caso hay que deshabilitar el launcher original con `pm disable-user --user 0 <paquete>`, después de comprobar el nuevo, y registrarlo para poder revertirlo.

5. Verificar el botón Inicio, Ajustes y las apps, reiniciar y volver a verificar (`verify.ps1`).

**Revertir:** volver a fijar el launcher anterior con `set-home-activity` o con `restore.ps1`, y desinstalar el APK desde Ajustes › Apps.

## Advertencias

- No se ejecutó `build-and-install.ps1` del proyecto original, que además concede permisos (`WRITE_SECURE_SETTINGS`, ubicación) y puede activar servicios de accesibilidad. Sin ellos, el launcher funciona, pero no muestra el nombre de la red Wi-Fi ni reasigna botones del mando.
- Al vincular dispositivos Bluetooth, algunos firmwares vuelven a habilitar el launcher original.
- Para actualizarlo: compilar una etiqueta nueva de cleanyourtv, reemplazar el APK y actualizar `SHA256SUMS.txt` y esta tabla.
