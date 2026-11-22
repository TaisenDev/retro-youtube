# RetroYT TV

Receptor propio para Android TV o Google TV con Android 8 o posterior. La TV reproduce el flujo HTTPS de YouTube con Media3. El iPad envía la dirección del video y la posición por la red local. El enlace se valida contra la huella de la TV y las órdenes se autorizan con el código que aparece en su pantalla.

## Compilar e instalar

Usa Android Studio con JDK 17, SDK 36 y Gradle 8.13. Abre esta carpeta como proyecto, o ejecuta `gradle :app:assembleDebug` con ese entorno. Instala `app/build/outputs/apk/debug/app-debug.apk` en un televisor de prueba, por ejemplo con `adb install` una vez conectado.

## Vincular

1. Abre RetroYT TV y deja el televisor y el iPad en la misma red local IPv4.
2. Abre un video en el iPad y toca **TV**, junto a CC y Calidad. Elige el receptor que aparece en la lista de dispositivos de la red.
3. Comprueba que la huella coincida con la pantalla del televisor e introduce el código de vinculación.
4. Usa el control del televisor o el menú **TV** del iPad para pausar, continuar o detener.

La detección usa DNS-SD/mDNS. Los dos dispositivos deben estar en la misma red con tráfico multicast permitido. El receptor escucha solo mientras la app de TV está abierta. El código cambia cuando vuelves a abrirla. Se admiten los formatos HLS y MP4 que YouTube permita abrir directamente desde el televisor. Si un flujo expiró, vuelve a abrir el video en el iPad antes de enviarlo.
