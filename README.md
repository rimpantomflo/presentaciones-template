# Plantilla de presentaciones HTML

Base reutilizable para crear una presentación por repositorio. Escribe el contenido en `guion.md` y genera diapositivas Reveal.js con PowerShell. El ejemplo incluye diez diapositivas, una imagen SVG, un gráfico Plotly y datos ficticios de mapa.

Versión inicial: **1.0.0**. `TEMPLATE_VERSION` identifica la base de cada presentación.

**Empieza aquí:** [Guía paso a paso: de la plantilla a una presentación nueva](GUIA-PASO-A-PASO.md). Incluye creación del repo, escritura del guion, imágenes y datos, generación, commits y entrega offline.

## Generar y abrir

Desde la carpeta del repositorio, en Windows PowerShell 5.1 o PowerShell 7:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\build-presentation.ps1
```

Abre `index.html` en el navegador. Los mapas geográficos normales necesitan internet para cargar Leaflet, Chart.js, los límites de países y el mapa de fondo. Los datos del mapa se incluyen en el HTML, por lo que no necesitas un servidor local.

Para compartir una presentación sin conexión:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\build-presentation.ps1 -OutputPath index_standalone.html -Standalone
```

Abre o comparte `index_standalone.html`. Incluye Reveal.js, imágenes locales, el gráfico Plotly local y los datos del mapa. El mapa usa un selector de regiones y un gráfico de estadios. Los enlaces externos siguen necesitando conexión; otros recursos remotos que añadas a tus gráficos no se incrustan automáticamente.

Cada ejecución también genera `export/index/` y `export/index_standalone/`. Puedes compartir la carpeta normal completa, o el HTML del paquete standalone. Estas carpetas se regeneran: conserva tus originales en `image/` y `data/`.

## Crear una presentación independiente

Desde el repositorio de la plantilla:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\new-presentation.ps1 -DestinationPath ..\sesion-mi-tema
```

El comando extrae la versión **confirmada en Git** de la plantilla e inicializa un repositorio nuevo en la carpeta indicada, que debe estar libre. No copia el historial de la plantilla ni sus exportaciones. No crea un remoto ni publica nada.

Después:

```powershell
cd ..\sesion-mi-tema
# Edita guion.md y añade tus recursos a image/ y data/.
git add .
git commit -m "Preparar presentación sobre mi tema"
```

Usa nombres que puedas reconocer después, por ejemplo `2026-10-sesion-cribado`. Conserva `TEMPLATE_VERSION` para saber de qué base partiste. Las sesiones finalizadas conservan su plantilla; incorpora futuras mejoras solo cuando te interesen. Puedes etiquetar una sesión entregada con `git tag presentada-2026-10-01`.

## Archivos que editas

| Archivo | Uso |
|---|---|
| `guion.md` | Contenido y orden de diapositivas. |
| `image/` | Imágenes originales de la sesión. |
| `data/` | JSON, tablas y gráficos HTML originales. |
| `template.html` | Apariencia y comportamiento común. |
| `agent-format.md` | Sintaxis y límites prácticos. |
| `PROMPT` | Instrucciones para preparar el guion con un agente. |
| `assets/vendor/` | Reveal.js y Plotly locales. |

Los HTML generados `index.html`, `index_standalone.html` y `export/` quedan fuera de Git. Si quieres guardar una entrega exacta, conserva el HTML standalone como archivo entregable o adjúntalo a una publicación del repositorio.

## Comprobar la plantilla

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Test-Template.ps1
```

Comprueba generación normal y offline, recursos locales, IDs únicos, inclusión de imágenes y gráficos después de párrafos y rechazo de mapas duplicados. Se ejecuta en una carpeta temporal.

## Procedencia

Derivada del generador y los componentes de `plantilla-sesion`, commit `76b876c`. Se han retirado guiones, imágenes, PDFs y resultados específicos de la sesión clínica. Consulta `assets/vendor/NOTICE.md` para las librerías incorporadas.
