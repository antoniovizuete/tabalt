# Primeros pasos

Tabalt trae el Alt+Tab de Windows a macOS: **⌥⇥ cambia entre ventanas**, no entre aplicaciones como ⌘⇥.

## Uso

| Atajo | Acción |
|---|---|
| ⌥⇥ | Abre el selector / siguiente ventana |
| ⌥⇧⇥, o ⇧ con el selector abierto | Ventana anterior |
| Soltar ⌥ | Enfoca la ventana seleccionada |
| Esc | Cancela |
| Ratón sobre una miniatura | La selecciona |
| Clic en una miniatura | Enfoca esa ventana |
| Ratón sobre una miniatura, clic en 🔴 🟡 🟢 | Cierra, minimiza o pone a pantalla completa esa ventana |

El elemento de la barra de menús (`⌥⇥`) abre **Settings…** (⌘,), busca actualizaciones o sale. En los ajustes puedes elegir:

- **Estilo**: miniaturas, iconos de app o títulos. Con miniaturas, **Customize…** permite ocultar el icono, el título, los iconos de estado (minimizada, app oculta, número de Space) o los controles de ventana; ocultar las ventanas minimizadas, las de apps ocultas o las de otros Spaces; y elegir cuántas miniaturas van por fila.
- **Tamaño**: pequeño, mediano, grande o automático (el mayor que cabe en pantalla).
- **Tema**: claro, oscuro o el del sistema.
- **Previsualizar la ventana seleccionada**: la muestra a tamaño real en su posición mientras cambias.
- **Abrir al iniciar sesión**.

## Descargar

Descarga `Tabalt-vX.Y.Z.zip` desde [Releases](https://github.com/antoniovizuete/tabalt/releases/latest), descomprímelo y mueve `Tabalt.app` a `/Applications`.

La app no está notarizada, así que macOS se negará a abrirla la primera vez. Quita la marca de cuarentena:

```sh
xattr -dr com.apple.quarantine /Applications/Tabalt.app
```

## Actualizaciones

Tabalt consulta las [releases de GitHub](https://github.com/antoniovizuete/tabalt/releases) al arrancar y una vez al día (o cuando quieras con **Check for Updates…** en el menú de la barra). Si hay una versión nueva, muestra sus notas y ofrece **Install and Relaunch**: descarga el zip, comprueba que es Tabalt con la versión anunciada, sustituye la app y la vuelve a abrir. Si la app está en una carpeta sin permiso de escritura, abre la página de la release.

Como la app se firma ad-hoc, macOS olvida los permisos de Accesibilidad y Grabación de pantalla tras cada actualización; Tabalt borra los permisos antiguos y los vuelve a pedir. Las compilaciones locales (`0.0.0`) nunca se actualizan solas.

Consulta las [novedades](/es/changelog) de cada versión.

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

- Usa APIs privadas de Accessibility (`_AXUIElementGetWindow`, `_AXUIElementCreateWithRemoteToken`) para encontrar ventanas en otros Spaces; una actualización de macOS podría romperlas.
- Las ventanas del Space actual salen por uso reciente; las de otros Spaces y las minimizadas, en el orden que da el sistema.
