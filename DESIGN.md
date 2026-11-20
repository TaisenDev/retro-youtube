---
colors:
  background: "#171715"
  surface: "#242420"
  text: "#F4F0E6"
  muted: "#BBB4A5"
  accent: "#F3BD69"
  divider: "#403C32"
  danger: "#FF9D90"
rounded:
  tile: 5px
  thumbnail: 4px
spacing:
  screen: 16px
  tablet: 28px
  grid-gap: 18px
---
# Design System: RetroYT

## Overview

La interfaz prioriza la búsqueda y el contenido del video. El fondo de carbón y el texto cálido crean continuidad con el reproductor. Las miniaturas son la imagen principal donde hay resultados.

## Colors

El ámbar señala acciones y selección. Los textos secundarios usan el tono arena. El color de peligro se reserva para borrar datos locales. El marco de reproducción usa negro.

## Typography

La búsqueda tiene un encabezado de 30 puntos. Los títulos de los videos usan el estilo Headline de UIKit y los metadatos usan Footnote. La información secundaria se mantiene próxima al título al que corresponde.

## Layout

Retrato usa dos columnas en el iPad mini y paisaje puede mostrar tres. El reproductor coloca la información debajo del video en retrato y a su lado en paisaje. Cola e Historial usan filas con posiciones de reproducción visibles.

## Shapes

Las miniaturas tienen bordes suavemente redondeados. La interfaz emplea separadores y capas de color para distinguir controles y superficies.

## Components

- Buscar conserva una barra de texto visible y usa controles de UIKit para filtrar por tipo de resultado.
- La miniatura 16:9 incluye la duración cuando está disponible. El control de cola tiene una zona táctil de 44 puntos.
- Los estados de búsqueda explican cómo continuar. Los errores de red ofrecen reintento.
- Editar muestra controles nativos para reordenar y quitar videos de Cola.
