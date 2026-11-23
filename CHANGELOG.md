# Cambios

## 0.3.3

- Nuevo icono de televisor de tubo y README con una captura de la pantalla de búsqueda.

## v0.3.2

- El botón Cast utiliza Google Cast integrado y el receptor multimedia predeterminado; ya no pide instalar una app en el televisor ni emparejarla manualmente.
- El descubrimiento de televisores se inicia solo al solicitar Cast y la app comparte título, canal, miniatura y posición de reproducción.
- El SDK iOS Sender 4.2.0 se descarga de Google, se verifica con SHA-256 y se reduce a armv7 fuera del repositorio.

## v0.3.1

- Búsqueda grande y centrada cuando no hay cuenta conectada. Explorar está en la barra superior y Descubrir aparece al conectar una cuenta.
- Control Cast junto a CC y Calidad. Búsqueda y contenido recomendado según la cuenta conectada.

## v0.3.0

- Inicio con búsqueda, acceso a enlaces copiados, continuación del último video y selección pública o publicaciones recientes de suscripciones.
- Reproducción HLS sin esperar una descarga preliminar del manifiesto. Menús de calidad y subtítulos que se abren mientras se preparan las opciones.
- Miniaturas con caché en disco, decodificación reducida y alternativa JPEG.
- Ajuste de reproducción en segundo plano, apagado por defecto. En la pantalla bloqueada se escucha el audio.
- Autorización mediante OAuth de Google, lectura de comentarios y Me gusta mediante YouTube Data API.
- Enlaces interactivos en las descripciones y primer envío local de videos.

## v0.2.1

- ImageIO reduce las miniaturas al tamaño de sus vistas. Una cola serial controla la decodificación, la caché se limita a 8 MiB y se vacía al recibir un aviso de memoria.
- Preparación y verificación de releases desde un commit de Git, con SHA‑256 y tag anotado.

## v0.2.0

- Cliente directo sin servicio intermedio, búsqueda al abrir, cola reordenable, historial y reanudación.
