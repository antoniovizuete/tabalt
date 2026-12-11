# Primeros pasos

Tabalt trae el Alt+Tab de Windows a macOS: **⌥⇥ cambia entre ventanas**, no entre aplicaciones como ⌘⇥.

## Uso

| Atajo | Acción |
|---|---|
| ⌥⇥ | Abre el selector / siguiente ventana |
| ⌥⇧⇥ | Ventana anterior |
| Soltar ⌥ | Enfoca la ventana seleccionada |
| Esc | Cancela |
| Ratón sobre una miniatura | La selecciona |
| Clic en una miniatura | Enfoca esa ventana |

El elemento de la barra de menús (`⌥⇥`) permite activar las miniaturas, abrir Tabalt al iniciar sesión o salir.

## Descargar

Descarga `Tabalt-vX.Y.Z.zip` desde [Releases](https://github.com/antoniovizuete/tabalt/releases/latest), descomprímelo y mueve `Tabalt.app` a `/Applications`.

La app no está notarizada, así que macOS se negará a abrirla la primera vez. Quita la marca de cuarentena:

```sh
xattr -dr com.apple.quarantine /Applications/Tabalt.app
```

## Compilar y ejecutar

Requiere macOS 14+ y las Command Line Tools de Xcode (`xcode-select --install`).

```sh
git clone https://github.com/antoniovizuete/tabalt.git
cd tabalt
./build.sh
open build/Tabalt.app
```

Para usar **Open at login**, copia antes `build/Tabalt.app` a `/Applications`.

## Permisos

- **Accesibilidad** (obligatorio): para capturar ⌥⇥ y enfocar ventanas.
- **Grabación de pantalla** (opcional): para las miniaturas. Sin él, se muestra el icono de la app.

Concédelos en **Ajustes del Sistema › Privacidad y seguridad**. La app se firma ad-hoc, así que macOS puede volver a pedirlos tras cada recompilación.

## Limitaciones

- Usa APIs privadas de macOS: Accessibility (`_AXUIElementGetWindow`, `_AXUIElementCreateWithRemoteToken`) para encontrar ventanas en otros Spaces, y SkyLight (`_SLPSSetFrontProcessWithOptions`, `SLPSPostEventRecordTo`) para traer al frente una sola ventana en lugar de todas las de la app. Una actualización de macOS podría romperlas.
- Las ventanas del Space actual salen por uso reciente; las de otros Spaces y las minimizadas, en el orden que da el sistema.
