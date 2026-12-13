# Órbita Cero

[Jugar en el navegador](https://martinc2015.github.io/invaders/)

Arcade espacial de siete niveles hecho en Godot 4 con el renderer Compatibility. Elegí **JUGAR** para empezar o **NIVELES** para volver a uno que ya hayas alcanzado. El navegador guarda los niveles desbloqueados.

Derribá toda la formación antes de que cruce la línea de defensa. Empezás con tres naves de reserva. Encadenar bajas rápidas hace que la flota acelere y dispare más seguido; la dificultad alcanzada se mantiene hasta el siguiente nivel. En el quinto y sexto nivel, pilotos salen de la formación en picada, disparan y vuelven a su puesto si sobreviven.

| Acción | Teclado | Pantalla táctil |
| --- | --- | --- |
| Mover la nave | Flechas o A / D | Mantené tocado el lado izquierdo o derecho |
| Disparar | Espacio, Enter, 0 o punto del teclado numérico | Automático |
| Pausar | Esc o P | Tocá **Pausa** |
| Activar o silenciar el sonido | **Sonido** | Tocá **Sonido** |
| Pantalla completa | Botón de pantalla completa o F11 | Depende del navegador |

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
