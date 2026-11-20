# RetroYT para iOS 8

RetroYT usa Objective-C, UIKit, NSURLSession y AVPlayer. El dispositivo principal es el iPad mini 1 con iOS 8.4.1 y jailbreak. El paquete declara iOS 8.0 como destino mínimo y admite iPad y iPhone.

## Uso

- **Buscar** está al abrir la app. Acepta títulos, temas y enlaces. Los filtros separan videos y canales.
- **Cola** guarda videos en el iPad. Usa el botón para añadir junto al resultado o en el reproductor. Desde **Editar** puedes reordenar o quitar videos.
- **Historial** registra los videos cuando comienza la reproducción. **En curso** muestra los que tienen una posición guardada. Completar un video limpia esa posición.
- **Ajustes** reúne cuenta de YouTube, calidad, reanudación y privacidad. Puedes borrar el historial y las posiciones por separado.

## Conexión y reproducción

El cliente consulta YouTube por HTTPS. La cuenta es opcional para las sugerencias personalizadas. El cliente conserva sus credenciales de cuenta en el Llavero y reconoce el ajuste histórico `rytInnerTubeKey` si existe en el dispositivo. La dirección del servidor de instalaciones anteriores ya no se consulta.

AVPlayer reproduce HLS o MP4 compatible cuando el adaptador obtiene una URL utilizable. Las calidades y los subtítulos dependen del video. El adaptador directo usa una interfaz de YouTube que puede cambiar. Puede haber videos sin un formato compatible con el iPad. Se verificaron la compilación armv7 y el paquete. La reproducción real y el inicio de sesión quedan pendientes de prueba en iOS 8.4.1.

## Enlaces

RetroYT admite `retroyt://watch?v=VIDEO_ID` y `retroyt://VIDEO_ID`. En Buscar puedes pegar enlaces válidos de `youtube.com` y `youtu.be`, incluidos videos incrustados y transmisiones en directo.

## Código

| Carpeta | Responsabilidad |
| --- | --- |
| `Source/App` | Arranque, navegación y enlaces externos. |
| `Source/Domain` | Modelos de video y formatos. |
| `Source/Data` | Cliente directo y persistencia local. |
| `Source/Design` | Colores, iconos, estados y miniaturas. |
| `Source/Features` | Búsqueda, cola, historial, reproductor y ajustes. |

El identificador de aplicación, el esquema de enlaces y las claves de historial, búsquedas, calidad y posiciones se conservan para actualizar sobre versiones anteriores.

## Compilar en Linux o WSL

Requiere Theos, un SDK 16.5 parcheado, un toolchain armv7 y `rsync`.

```sh
export THEOS=/ruta/a/theos
bash build.sh
```

El script compila desde una carpeta temporal y deja el `.deb` en `app/artifacts/`.
