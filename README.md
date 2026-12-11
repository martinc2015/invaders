# Órbita Cero

[Jugar en el navegador](https://martinc2015.github.io/invaders/)

Arcade espacial de un solo nivel hecho en Godot 4 con el renderer Compatibility. La presentación animada abre en pantalla completa en escritorio. Elegí **JUGAR** para defender la órbita con tres vidas.

La flota avanza de lado a lado, baja al rebotar y contraataca. Cada impacto rompe un segmento de uno de los dos escudos, sea tuyo o de la flota. Derribá todas las naves para ganar. Si la flota cruza la línea de defensa o perdés tus tres vidas, podés volver a intentar el nivel.

| Acción | Teclado | Pantalla táctil |
| --- | --- | --- |
| Mover la nave | Flechas o A / D | Mantené **IZQ.** o **DER.** |
| Disparar | Espacio | Mantené **DISPARAR** |
| Pausar | P | Tocá **Pausa** |
| Silenciar los efectos | **Sonido** | Tocá **Sonido** |
| Volver a jugar | Enter o **Volver a jugar** | Tocá **Volver a jugar** |
| Cambiar pantalla completa en escritorio | F11 para alternar · Esc para salir | |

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
