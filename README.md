# Órbita Cero

[Jugar en el navegador](https://martinc2015.github.io/invaders/)

Arcade espacial de siete niveles hecho en Godot 4 con el renderer Compatibility. Elegí **JUGAR** para empezar o **NIVELES** para volver a uno que ya hayas alcanzado. El navegador guarda los niveles desbloqueados.

## Editor de autor

Abrí el [editor en su propia página](https://martinc2015.github.io/invaders/editor.html). El juego normal conserva su propia página, **index.html**, sin acceso al editor. En Godot de escritorio, arrancá con `godot --path godot -- --editor-map`. El enlace al editor no tiene contraseña: cualquiera que tenga la URL puede abrirlo. Para acceso privado, serví la exportación localmente o en un alojamiento con permisos.

Identificá el nivel con un número a partir de 8 y un nombre opcional. Elegí fondo, paleta de naves y color de barreras. Seleccioná una pieza y colocala con clic o toque. **Seleccionar** permite elegir una nave o barrera colocada y moverla con otro clic; Escape cancela la selección. **Borrador** elimina la pieza que toques. Podés ubicar hasta cuatro barreras, una nave superior y hasta 60 enemigos entre todos los modelos. **Probar mapa** abre una partida y podés volver al editor desde la pausa o al terminar. El borrador se guarda en este navegador o en el almacenamiento local de Godot.

**Exportar JSON** guarda un borrador portable. **Importar JSON** valida el archivo entero antes de reemplazar el borrador. El formato de versión 1 contiene:

- `version` igual a 1, `number` entero entre 8 y 9999 y `name` de hasta 60 caracteres.
- `background` y `palette` entre 1 y 7, siguiendo el orden de la campaña, y `shield_color` entre 0 y 5 para blanco, azul, verde, rojo, violeta y esmeralda.
- `pieces` con una lista de objetos. Cada objeto contiene `kind`, `x` e `y`. Las coordenadas enteras representan la esquina superior izquierda en el tablero lógico de 960 × 520. Los tipos son `invasor`, `comando`, `nebula_a`, `nebula_b`, `dive5`, `dive6`, `dive7`, `upper`, `tractor` y `shield`.

Para incorporar un nivel, compartí el JSON aprobado con quien mantiene la campaña. La futura integración debe versionar ese archivo, validarlo con `map_layout.gd`, asignar su número en el orden de la campaña y añadir las pruebas de progresión y balance correspondientes. Importar o exportar en el editor solo modifica el borrador.

Derribá toda la formación antes de que cruce la línea de defensa. Empezás con tres naves de reserva. Encadenar bajas rápidas hace que la flota acelere y dispare más seguido; la dificultad alcanzada se mantiene hasta el siguiente nivel. En el quinto y sexto nivel, pilotos salen de la formación en picada, disparan y vuelven a su puesto si sobreviven.

| Acción | Teclado | Pantalla táctil |
| --- | --- | --- |
| Mover la nave | Flechas o A / D | Mantené tocado el lado izquierdo o derecho |
| Disparar | Espacio, Enter, 0 o punto del teclado numérico | Automático |
| Pausar | Esc o P | Tocá **Pausa** |
| Activar o silenciar el sonido | **Sonido** | Tocá **Sonido** |
| Pantalla completa | Botón de pantalla completa o F11 | Depende del navegador |

### Mando Xbox

Usá el stick izquierdo o la cruceta para moverte y recorrer los menús (arriba/abajo).
**A** dispara al mantenerlo o confirma en el menú; **B** vuelve atrás; **Start** pausa y reanuda.
En navegador, si no detecta el mando al abrir, hacé clic en la página y presioná un botón del mando.

## Ejecutar y probar

Abrí godot/project.godot con Godot 4 y ejecutá el proyecto con F5. Desde la raíz también podés usar estos comandos.

~~~sh
godot --path godot
godot --headless --path godot --script tests/smoke.gd
~~~

## Exportar para navegador

Con la plantilla Web de tu versión de Godot instalada, usá el preset **Web**. La exportación usa WebAssembly, WebGL 2 y un solo hilo. Serví la carpeta exportada por HTTP.

~~~sh
mkdir -p web
godot --headless --path godot --export-release Web ../web/index.html
python -m http.server --directory web 8000
~~~

Abrí http://localhost:8000. El juego ocupa toda la ventana desde la presentación y solicita pantalla completa al elegir **JUGAR**. Si el navegador la rechaza, la partida empieza en la ventana. Salir de pantalla completa conserva la partida.

El shell godot/web_shell.html incluye la marca de despliegue INVADERS_BUILD_METADATA. El pie lee window.invadersBuildVersion, window.invadersPublishedText y window.invadersCommitLogin cuando están disponibles.

GitHub Actions exporta el proyecto y actualiza la versión con cada publicación de `main`. El HTML anterior queda en el historial de Git.
