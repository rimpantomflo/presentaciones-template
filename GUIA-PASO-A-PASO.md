# De la plantilla a una presentación nueva

Esta guía recorre el proceso completo en Windows: crear la carpeta de una sesión, escribir su contenido, generar el HTML, guardar los cambios y preparar la entrega.

## 1. Abre PowerShell en la plantilla

Abre PowerShell y entra en la carpeta de la plantilla:

```powershell
Set-Location "C:\Users\h501vrae\Desktop\Projectes\presentacions_master\presentaciones-template"
```

Puedes comprobar que estás en la carpeta correcta con `Get-Location`. Debes ver `README.md`, `guion.md`, `template.html` y la carpeta `scripts`.

La plantilla es tu punto de partida reutilizable. El contenido de una sesión concreta lo prepararás en su nueva carpeta.

## 2. Crea el repositorio de tu sesión

Elige un nombre, por ejemplo `2026-10-sesion-cribado`, y ejecuta:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\new-presentation.ps1 -DestinationPath ..\2026-10-sesion-cribado
```

El comando crea esta carpeta al lado de la plantilla:

```text
presentacions_master/
  presentaciones-template/
  2026-10-sesion-cribado/
```

La carpeta de destino debe ser nueva. El comando copia los archivos de la plantilla confirmados en Git, crea un repositorio independiente y prepara sus archivos para el primer commit. Copia tu nombre y correo configurados en la plantilla. No crea un repositorio en GitHub ni publica archivos.

Entra en la nueva sesión:

```powershell
Set-Location ..\2026-10-sesion-cribado
```

Abre **esta nueva carpeta** en tu editor. A partir de aquí, los comandos se ejecutan dentro de la sesión.

## 3. Escribe el guion

Edita `guion.md`. Al principio contiene diez diapositivas de ejemplo; puedes modificarlas, quitar las que no necesitas o sustituir todo el contenido.

Ejemplo mínimo para empezar:

```markdown
<portada>
Cribado: propuesta de mejora
---
Sesión del servicio
---
Tu nombre | Tu servicio
</portada>

---

## Objetivo
- Definir a quién vamos a evaluar.
- Identificar las oportunidades de mejora.
- Acordar los próximos pasos.

---

## Mensaje principal
<alert type="info">
Escribe aquí la idea que quieres que recuerde el público.
</alert>

---

# Gracias
## Preguntas
```

Reglas básicas:

- `---` en una línea propia separa las diapositivas; es necesario entre slides.
- `## Título` inicia el contenido de una diapositiva normal.
- `- ` crea un punto de lista.
- `**texto**` marca negrita.
- `[Fuente: Referencia bibliográfica]` añade una fuente al pie.
- Una línea que empieza por `//` es un comentario que no se presenta.

Para tablas, KPIs, pestañas, tarjetas, imágenes que se giran y otros componentes, consulta [agent-format.md](agent-format.md). El `guion.md` original de la plantilla también sirve como ejemplo.

## 4. Añade tus imágenes, gráficos y datos

Guarda las imágenes originales en `image/`. Por ejemplo, copia una figura como `image/mi-figura.png` y escribe en la slide:

```text
[Image: image/mi-figura.png | Título de la figura | center | 70%]
```

Para un gráfico interactivo HTML, guarda el archivo en `data/plots/` y escribe:

```text
[PlotFull: data/plots/mi-grafico.html | Título del gráfico | center | 100% | 460px]
```

El archivo debe funcionar al abrirlo por sí solo. El gráfico de ejemplo usa Plotly local y puedes adaptarlo cambiando sus etiquetas y valores.

Los mapas usan un JSON en `data/`. Si los necesitas, adapta `data/ejemplo.json` y la línea `<map>` del guion. Sus datos iniciales son ficticios y las etiquetas del componente son clínicas; el formato está explicado en `agent-format.md`.

Si tu sesión no necesita gráficos o mapas, elimina esas slides del guion. Puedes conservar sus archivos de ejemplo o retirarlos de tu repo de sesión.

## 5. Genera y revisa la presentación

Desde la carpeta de la sesión, ejecuta:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\build-presentation.ps1
```

El comando crea `index.html` y dos paquetes dentro de `export/`.

Abre `index.html` con doble clic desde el Explorador de archivos. Usa las flechas para avanzar y retroceder; algunos elementos aparecen progresivamente al avanzar. Los mapas geográficos normales necesitan internet.

Revisa los títulos, las figuras, el tamaño del texto y las referencias. Si algo debe cambiar, edita `guion.md` o sus recursos y vuelve a ejecutar el comando. Puedes actualizar la página del navegador para ver el resultado.

Edita `template.html` únicamente si quieres cambiar el aspecto común. El HTML generado se sustituye en el siguiente build.

## 6. Guarda el trabajo en Git

Una vez preparado el contenido:

```powershell
git status
git add .
git commit -m "Preparar sesión de cribado"
```

Repite `git add .` y un commit con un mensaje descriptivo cuando termines una revisión importante. El historial pertenece a esta sesión y es independiente del de la plantilla.

`guion.md`, imágenes, datos, scripts y plantilla se guardan en Git. `index.html`, `index_standalone.html` y `export/` están ignorados porque se generan de nuevo. `TEMPLATE_VERSION` conserva la versión de base utilizada.

## 7. Prepara el archivo para compartir o presentar sin conexión

Ejecuta:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\build-presentation.ps1 -OutputPath index_standalone.html -Standalone
```

Abre `index_standalone.html` y comprueba la presentación final. Para probar el uso offline puedes abrirla sin conexión a internet.

Comparte **`index_standalone.html`**: incorpora las imágenes locales, Reveal.js, el gráfico Plotly local y los datos del mapa. En este modo, el mapa geográfico se convierte en un selector de regiones. Los enlaces externos y otros recursos remotos que añadas siguen necesitando internet.

Si quieres compartir la versión normal con sus carpetas, copia la carpeta completa `export/index/`. Las exportaciones se regeneran; conserva los recursos originales en `image/` y `data/`.

Para marcar el estado de una sesión entregada, puedes crear una etiqueta después de guardar el último commit:

```powershell
git tag presentada-2026-10-01
```

Conserva el HTML standalone entregado si necesitas recuperar exactamente ese archivo. No se guarda automáticamente en Git.

## 8. Empieza la siguiente sesión

Vuelve a la plantilla y repite el paso 2 con otro nombre de carpeta. Cada nueva sesión parte de la versión confirmada en Git de la plantilla en ese momento.

Las mejoras generales se hacen en `presentaciones-template` y se confirman allí con un commit. Las sesiones anteriores conservan su propia versión; puedes incorporar una mejora concreta cuando te interese.

## Si algo falla

| Mensaje o problema | Qué comprobar |
|---|---|
| La carpeta de destino ya existe | Elige otro nombre para la nueva sesión. |
| No se encuentra `scripts/build-presentation.ps1` | Ejecuta el comando desde la carpeta raíz de la sesión. |
| No se encuentra una imagen, gráfico o JSON | Comprueba la ruta escrita en el guion y que el archivo existe. |
| No se ven las últimas modificaciones | Guarda el guion, genera de nuevo y actualiza el navegador. |
| La slide tiene demasiado contenido | Reparte el contenido en varias slides separadas por `---`. |
| El mapa geográfico no carga | Comprueba internet o utiliza la salida standalone. |
| Git pide nombre o correo | Configura `git config user.name "Tu nombre"` y `git config user.email "tu@email"` en la sesión. |

El [README](README.md) reúne los comandos rápidos. [agent-format.md](agent-format.md) explica los componentes y [PROMPT](PROMPT) contiene las instrucciones para preparar el guion con un agente.
