# Releases de RetroYT

## Preparar y verificar

En Linux o WSL con el mismo Theos armv7 y SDK 16.5 usados para compilar la app, actualiza `app/control`, `app/Resources/Info.plist` y [CHANGELOG.md](CHANGELOG.md). Confirma esos cambios en Git antes de ejecutar:

```sh
export THEOS=/ruta/a/theos
bash tools/release.sh prepare
bash tools/release.sh verify dist/v0.2.1
```

La preparación trabaja con un archivo del commit, incluso cuando hay artefactos locales ignorados. Comprueba la versión del paquete y del bundle, armv7, iOS 8.0, la firma de paquete y la declaración de iPad. El resultado es el `.deb`, `SHA256SUMS` y `RELEASE.txt`, que vincula su hash con el commit. Cada versión tiene una carpeta separada que se conserva si vuelves a ejecutar el comando.

En el iPad prueba búsquedas públicas, desplazamiento rápido, añadir y reordenar la cola, reanudar y reproducir varios videos directamente. El éxito de la compilación no demuestra que YouTube entregue un formato compatible en todos los casos.

## Crear el tag y preparar el borrador de GitHub

Cuando tengas configurado `origin`, usa la versión de `dist` que acabas de verificar. El tag local incluye el commit y el SHA‑256. Añade `--sign` a `release.sh tag` si tienes una clave de firma de Git configurada.

```sh
tag=v0.2.1
release_dir="dist/$tag"
bash tools/release.sh tag "$release_dir"
git push origin "refs/tags/$tag"
gh release create "$tag" "$release_dir/"*     --verify-tag --draft --notes-from-tag --title "RetroYT $tag"
```

Antes de publicar, revisa los archivos adjuntos y pega el apartado de la versión del changelog en el borrador. Los [lanzamientos inmutables de GitHub](https://docs.github.com/en/code-security/how-tos/secure-your-supply-chain/establish-provenance-and-integrity/prevent-release-changes) protegen los archivos y el tag de las releases después de publicarlas cuando el repositorio tiene habilitada esa opción. Una corrección posterior lleva una versión nueva.
