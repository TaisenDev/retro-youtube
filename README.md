<img src="docs/media/icon-rounded.svg" width="72" height="72" alt="">

# RetroYT

Cliente nativo de YouTube para iPad mini 1 con iOS 8 y jailbreak. Busca videos por nombre o enlace y retoma lo que estabas viendo.

<img src="docs/media/inicio.png" width="360" alt="Pantalla de búsqueda de RetroYT en iPad">

## Uso

- **Buscar** acepta títulos, canales y enlaces de YouTube. La cola, el historial y la posición se guardan en el iPad.
- **Ajustes → Cuenta de YouTube** habilita suscripciones y Me gusta mediante la autorización de Google. La búsqueda pública funciona sin iniciar sesión.
- **Reproducción** reúne subtítulos, calidad, reproducción con la pantalla bloqueada y Google Cast. Cast usa el receptor integrado de la TV cuando el formato y la URL son compatibles.

## Compilar

Con Theos y el SDK iOS 16.5 preparado para ARMv7, ejecuta `bash app/build.sh`. El paquete queda en `app/artifacts/`.

[Cuenta, enlaces y Cast](app/README.md) · [Versiones y cambios](https://github.com/TaisenDev/retro-youtube/releases)

Creado por [TaisenDev](https://github.com/TaisenDev).
