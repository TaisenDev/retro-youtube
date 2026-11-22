# Cambios

## v0.2.1

- ImageIO reduce las miniaturas al tamaño de sus vistas. Una cola serial controla la decodificación, la caché se limita a 8 MiB y se vacía al recibir un aviso de memoria.
- Preparación y verificación de releases desde un commit de Git, con SHA‑256 y tag anotado.

## v0.2.0

- Cliente directo sin servicio intermedio, búsqueda al abrir, cola reordenable, historial y reanudación.
