# Sintaxis de la plantilla

El contenido y su orden proceden de `guion.md`. El generador aplica los componentes de `template.html`; no necesita diseñar cada sesión desde cero.

## Diapositivas

- Separa cada diapositiva con `---` en una línea propia. El separador es obligatorio entre slides.
- Usa `## Título` al principio de una diapositiva normal.
- Usa `<portada>` con tres bloques separados por `---`: título, subtítulo y autor/equipo.
- Usa `# Gracias` y, opcionalmente, `## Preguntas` para el cierre. Las slides que empiezan con `#` solo utilizan esas dos primeras líneas.
- Las líneas que empiezan por `//` son comentarios privados y no se renderizan.
- Usa `**negrita**`, listas con `- `, sublistas indentadas y tablas Markdown simples con barras verticales.
- `[Fuente: Referencia]` añade una fuente al pie; admite varias referencias por slide.

## Medios

```text
[Image: image/ejemplo.svg | Pie de imagen | center | 60%]
[Plot: data/plots/ejemplo.html | Pie | center | 82% | 340px]
[PlotFull: data/plots/ejemplo.html | Pie | center | 100% | 460px]
```

La alineación admite `left`, `center` o `right`. Las imágenes también admiten opciones finales `fragment`, `transparent` y un identificador de destino. Los gráficos deben poder abrirse por sí solos. Para Plotly local usa `../../assets/vendor/plotly.min.js` en los HTML de `data/plots/`.

Otros ajustes: `[ListSize: large|medium|small|auto]` y `[x1.2em]Texto[/x]`. Los tamaños inline deben incluir unidad: `px`, `em`, `rem` o `%`.

## Componentes

Todos los bloques siguientes, salvo `<map>`, se cierran con su etiqueta correspondiente.

| Componente | Contenido |
|---|---|
| `<kpi>` | Una línea por indicador: `valor | descripción | color`. Colores: `rojo`, `naranja`, `amarillo`, `verde`. |
| `<split>` | Dos columnas separadas por `---`. |
| `<tabs>` | Cada pestaña empieza con `[Tab: Título]`; debajo va su texto, lista o medio. |
| `<accordion>` | Cada pregunta empieza con `**Pregunta**`; debajo va la respuesta. |
| `<cards>` | Cada tarjeta empieza con `**Título**`; debajo va su contenido. Opciones: `cols="3"` o `cols="4"`, `compact="true"`. |
| `<timeline>` | Una línea por hito: `fecha | descripción`. |
| `<gallery>` | Una línea por imagen: `image/archivo.png | Etiqueta`. Admite `rows="3,4"`. |
| `<links>` | Una línea por enlace: `URL | título | descripción`. |
| `<alert type="warning">` | Mensaje breve. Tipos: `warning`, `success`, `info`. |
| `<map id="1" data="data/ejemplo.json" default="Spain">` | Mapa independiente con su propio JSON e ID único. No necesita cierre. |

Dentro de una card puedes incluir `[FlipImage: image/archivo.png | resize]`. En una gallery:

```text
[FlipImage: image/frente.png | back: image/dorso.png | Etiqueta | front:120% | resize=60%]
```

`back:` permite varias imágenes separadas por comas. `frontscale:1.5` escala la imagen frontal. `<button href="#/2">Ir a la diapositiva</button>` crea un enlace de navegación; `<hr>` añade un divisor.

## Datos de mapa

Cada región tiene `val` (porcentaje), `underdiag` (porcentaje), `delay` (texto) y `stages` (cinco valores en el orden G1-2, G3a, G3b, G4, G5). Usa valores que sumen 100 si representan una distribución completa. Las etiquetas del mapa son clínicas: adapta las etiquetas y el esquema conjuntamente si usas otra temática.

`data/ejemplo.json` contiene datos ficticios. El generador incluye estos datos en las salidas normal y offline. No añadas identificadores personales a los archivos que compartas.

## Densidad y comprobaciones

Como orientación: hasta seis bullets, cuatro KPIs, cuatro pestañas, seis cards o hitos y ocho filas de tabla. Distribuye el contenido en varias slides cuando sea demasiado largo. El generador no divide automáticamente las diapositivas ni garantiza que cualquier cantidad de contenido quepa.

Mantén títulos y referencias breves, IDs de mapas e imágenes únicos y rutas relativas al repositorio. Revisa la salida en navegador antes de presentar. El gráfico principal tiene un máximo de 620 px de altura y el gráfico de una tab, 540 px.
