# RetroYT para iOS 8

RetroYT usa Objective-C, UIKit, NSURLSession y AVPlayer. El dispositivo principal es el iPad mini 1 con iOS 8.4.1 y jailbreak. El paquete declara iOS 8.0 como destino mínimo y admite iPad y iPhone.

## Uso

- **Buscar** está al abrir la app. Acepta títulos, temas y enlaces. Los filtros separan videos y canales.
- **Cola** guarda videos en el iPad. Usa el botón para añadir junto al resultado o en el reproductor. Desde **Editar** puedes reordenar o quitar videos.
- **Historial** registra los videos cuando comienza la reproducción. **En curso** muestra los que tienen una posición guardada. Completar un video limpia esa posición.
- **Ajustes** reúne cuenta de YouTube, calidad, reanudación y privacidad. Puedes borrar el historial y las posiciones por separado.

## Conexión y reproducción

El cliente consulta YouTube por HTTPS. La búsqueda y la reproducción públicas funcionan sin cuenta. El cliente conserva la sesión autorizada en el Llavero del dispositivo.

### Conectar una cuenta

1. En Google Cloud habilita YouTube Data API v3 y crea un cliente OAuth del tipo **TV y dispositivos con entrada limitada**. Si el proyecto está en prueba, añade tu cuenta a los usuarios autorizados.
2. En **Ajustes → Cuenta de YouTube**, ingresa el ID y secreto de ese cliente. Autoriza el código que muestra el iPad desde la página de Google, también disponible desde un equipo con navegador moderno.
3. El inicio ordena las publicaciones recientes de hasta doce canales suscritos según relevancia. En la ficha de cada video puedes leer comentarios principales y marcar o quitar Me gusta. La portada personalizada de la web y la escritura de comentarios no están disponibles a través de este flujo.

### Abrir enlaces

Toca un enlace de YouTube en una descripción para reproducirlo dentro de RetroYT. Desde otra app, copia el enlace y pégalo en la búsqueda. En Safari puedes crear un favorito **Abrir en RetroYT** y editar su dirección a:

```javascript
javascript:location.href='retroyt://open?url='+encodeURIComponent(location.href)
```

Úsalo sobre la página de un video. iOS 8 no ofrece Universal Links para asignar enlaces HTTPS de otras apps a RetroYT.

### Pantalla bloqueada

Activa **Ajustes → Reproducción → Reproducción en segundo plano** si quieres seguir escuchando al bloquear el iPad o cambiar de app. La pantalla de bloqueo ofrece controles de reproducción. El ajuste está apagado por defecto.

AVPlayer reproduce HLS o MP4 compatible cuando el adaptador obtiene una URL utilizable. Las calidades y los subtítulos dependen del video. El adaptador directo usa una interfaz de YouTube que puede cambiar. Puede haber videos sin un formato compatible con el iPad.

### Enviar a una TV con Google Cast

El botón Cast usa el SDK oficial iOS Sender 4.2.0 y el receptor multimedia predeterminado de Google (`CC1AD845`). No instala ni requiere RetroYT TV. El televisor debe tener Chromecast/Google Cast integrado, compartir la red local y poder acceder a la URL del video. La TV reproduce el flujo directamente; algunos enlaces o formatos que solo funcionan en AVPlayer pueden no ser compatibles con el receptor Cast.

El proyecto está fijado a una versión del SDK cuyo podspec oficial declara iOS 8.0. Se descarga desde `developers.google.com` y el script comprueba su SHA-256 antes de extraerlo y conservar solo armv7. El binario no se guarda en Git; Theos lo enlaza desde `app/Vendor/GoogleCast/` y empaqueta el recurso necesario. Para prepararlo manualmente, define `THEOS` y ejecuta `bash tools/fetch-google-cast-sdk.sh` desde la raíz del repositorio. El SDK es antiguo porque el iPad mini 1 no puede usar las versiones actuales.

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

Requiere Theos, un SDK 16.5 parcheado, un toolchain armv7, `rsync`, `curl`, `sha256sum` y `unzip`. La primera compilación descarga unos 20 MiB del SDK oficial de Google Cast.

```sh
export THEOS=/ruta/a/theos
bash build.sh
```

El script compila desde una carpeta temporal y deja el `.deb` en `app/artifacts/`.
