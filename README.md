# Tabalt

Alt+Tab al estilo Windows para macOS: **⌥⇥ cambia entre ventanas**, no entre aplicaciones como ⌘⇥.

## Uso

| Atajo | Acción |
|---|---|
| ⌥⇥ | Abre el selector / siguiente ventana |
| ⌥⇧⇥ | Ventana anterior |
| Soltar ⌥ | Enfoca la ventana seleccionada |
| Esc | Cancela |

Incluye ventanas minimizadas, de apps ocultas y de otros Spaces, con miniatura de cada una.

Menú en la barra (`⌥⇥`): mostrar miniaturas, abrir al iniciar sesión, salir.

## Compilar y ejecutar

Requiere macOS 14+ y las Command Line Tools de Xcode (`xcode-select --install`).

```sh
./build.sh
open build/Tabalt.app
```

Para "Abrir al iniciar sesión", copia antes `build/Tabalt.app` a `/Applications`.

## Permisos

- **Accesibilidad** (obligatorio): capturar ⌥⇥ y enfocar ventanas.
- **Grabación de pantalla** (opcional): miniaturas. Sin él se muestra el icono de la app.

La app se firma ad-hoc, así que macOS puede volver a pedir los permisos tras cada recompilación.

## Limitaciones

- Usa APIs privadas de Accessibility (`_AXUIElementGetWindow`, `_AXUIElementCreateWithRemoteToken`) para encontrar ventanas en otros Spaces; una actualización de macOS podría romperlas.
- Las ventanas del Space actual salen por uso reciente; las de otros Spaces y minimizadas, en el orden que da el sistema.
