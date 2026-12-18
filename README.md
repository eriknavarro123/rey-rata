# 🐀 Rey Rata

Videojuego multijugador asimétrico hecho con **Godot 4**. Una casa, un Dueño y una plaga de ratas que quiere robar el queso y escapar.

> Un jugador es el **Dueño** de un restaurante de cinco estrellas y el resto son **ratas**. Las ratas deben robar todos los quesos que puedan y escapar por la puerta del jardín antes de que se acabe el tiempo. El Dueño tiene que atraparlas con la escoba, la linterna, las trampas de pegamento y la aspiradora. Y cada rata capturada **se convierte en gato** y pasa al bando de la casa.

---

## Índice

- [Cómo se juega](#cómo-se-juega)
- [Controles](#controles)
- [Modo multijugador](#modo-multijugador)
- [Requisitos y cómo ejecutarlo](#requisitos-y-cómo-ejecutarlo)
- [Estructura del proyecto](#estructura-del-proyecto)
- [Modo de pruebas](#modo-de-pruebas)
- [Licencia](#licencia)

---

## Cómo se juega

Al empezar la partida se **sortea** quién es el Dueño entre todos los jugadores (el anfitrión incluido). El resto son ratas.

### 🐀 Ratas

- Son pequeñas y rápidas, y caben por los conductos de 0,6 m por los que no pasan el Dueño ni los gatos.
- **Correr** gasta una barra de resistencia; si se agota, no pueden volver a correr hasta recuperar un poco.
- **E** recoge un queso al instante. **Mantener E durante 2 s** desactiva una trampa de pegamento.
- Si una rata se queda **pegada** en una trampa, puede soltarse saltando repetidamente.
- Chillan cada pocos segundos (sonido 3D) y dejan una **estela de olor** que los gatos pueden seguir. Correr hace más ruido.
- La rata con más quesos se convierte en el **Rey Rata** (aviso dorado en pantalla).

### 🧹 Dueño

Juega en primera persona y lleva cuatro herramientas:

| Tecla | Herramienta | Qué hace |
|:-----:|-------------|----------|
| 1 | **Escoba** | Golpe cuerpo a cuerpo delante del Dueño. |
| 2 | **Linterna** | Se enciende y se apaga con clic. Ralentiza a las ratas dentro del haz de luz. |
| 3 | **Trampa** | Coloca una trampa de pegamento donde apunta (máximo 3 a la vez). |
| 4 | **Aspiradora** | Manteniendo el clic, tira de las ratas hacia la boquilla y las captura al llegar. Alcanza a ratas bajo muebles y en la boca de los conductos. |

### 🐈 Gatos

Cuando una rata es capturada, ese jugador pasa a controlar un **gato** en el mismo sitio y ayuda al Dueño a cazar a las demás.

### 🏆 Cómo se gana

- **Las ratas ganan** si reúnen el cupo de quesos entre todas (se abre la puerta de salida) y **una rata cruza la puerta**.
- **El Dueño y los gatos ganan** si no queda ninguna rata viva o si se acaba el tiempo.

### ⚖️ Dificultad según los jugadores

El cupo de quesos y el tiempo se ajustan al número de ratas con las que empieza la partida:

| Jugadores | Ratas | Quesos | Tiempo |
|:---------:|:-----:|:------:|:------:|
| 2 | 1 | 14 | 2:00 |
| 3 | 2 | 29 | 2:10 |
| 4 | 3 | 43 | 2:20 |
| 5 | 4 | 57 | 2:30 |
| 6 | 5 | 71 | 2:40 |
| 7 | 6 | 86 | 2:50 |
| 8 | 7 | 100 | 3:00 |

> Una partida de un solo jugador es un **modo de prueba**: el jugador es el Dueño, no hay ratas y la partida no termina.

---

## Controles

| Acción | Control |
|--------|---------|
| Moverse | `W` `A` `S` `D` o flechas |
| Saltar | `Espacio` |
| Correr (ratas) | `Shift` |
| Interactuar / recoger queso / desactivar trampa | `E` |
| Habilidad (mantener) | `Q` |
| Mirar | Ratón |
| Acción principal (golpear, encender linterna, colocar trampa, aspirar) | Clic izquierdo |
| Acción secundaria | Clic derecho |
| Elegir herramienta (Dueño) | `1` `2` `3` `4` o rueda del ratón |
| Soltar el ratón / pausar el control | `Esc` |
| Panel de diagnóstico de red y reglas | `F3` |

---

## Modo multijugador

Red P2P nativa de Godot 4 (ENet), de **2 a 8 jugadores**. El anfitrión actúa como servidor y **valida todo lo que decide la partida**: capturas, quesos, trampas y marcador.

### Crear una sala

1. Abre el juego y elige tu nombre.
2. Pulsa **Crear sala**. El menú te muestra tu IP y un código corto de sala.
3. Cuando estén todos, pulsa **Empezar partida**.

### Unirse a una sala

1. Pulsa **Unirse** e introduce la IP del anfitrión (`192.168.x.x`, o `IP:puerto`) o su código de sala.
2. Espera a que el anfitrión empiece la partida.

### Notas de conexión

- Puerto por defecto: **UDP 7777**.
- En la **misma red local** funciona directamente.
- Por **Internet**, el anfitrión debe abrir el puerto UDP 7777 en su router, o bien jugar con una red virtual tipo ZeroTier, Radmin VPN o Tailscale.
- Para probar solo, abre **dos instancias** del juego desde Godot: *Depurar → Personalizar ejecución de instancias*. Una crea la sala y la otra se une con `127.0.0.1`.

---

## Requisitos y cómo ejecutarlo

- **[Godot 4.2 o superior](https://godotengine.org/download)** (versión estándar, no hace falta la de .NET).

```bash
git clone https://github.com/TU_USUARIO/rey-rata.git
```

1. Abre Godot y pulsa **Importar**.
2. Selecciona el archivo `project.godot` de la carpeta `rey-rata`.
3. Pulsa **Importar y editar** y después **F5** para ejecutar.

No necesita archivos de audio externos: los sonidos (chillidos, linterna, trampas, aspiradora) se generan por código.

---

## Estructura del proyecto

```
rey-rata/
├── addons/
│   └── godot_mcp_toolkit/     # Plugin de desarrollo (Godot ↔ Claude por MCP)
├── scenes/
│   ├── network/lobby.tscn     # Menú: crear sala, unirse, previsualizar mapa
│   ├── players/               # Rata, Dueño y gato
│   ├── props/                 # Queso, trampa de pegamento, puerta de salida
│   ├── game.tscn              # Partida en red
│   ├── main.tscn              # Escena de previsualización del mapa
│   ├── map.tscn               # Mapa (se genera por código)
│   ├── test_players.tscn      # Escena de pruebas de personajes
│   └── ui.tscn                # Interfaz de la partida (HUD)
└── scripts/
    ├── game/                  # Reglas de la partida (game_manager.gd)
    ├── map/                   # Generador procedural del mapa y sus zonas
    ├── network/               # Red, lobby, mundo de juego, marcador y HUD
    ├── players/               # Controladores de rata, Dueño y gato
    └── props/                 # Lógica de quesos, trampas y puerta
```

### Cómo funciona por dentro

- **Mapa:** un restaurante de cinco estrellas de 64 × 60 m (cocina, almacén, alas oeste y este, pasillo de servicio y jardín). Se genera por código con una **semilla fija**, así todos los jugadores ven el mismo mapa.
- **Red:** cada jugador simula su propio personaje y lo replica con `MultiplayerSynchronizer`. Los personajes y los objetos los crea el servidor con `MultiplayerSpawner`.
- **Reglas:** `game_manager.gd` controla el tiempo, el cupo de quesos, la puerta y el final de la partida. El estado se envía a todos los jugadores varias veces por segundo.

---

## Modo de pruebas

La escena `scenes/test_players.tscn` sirve para probar los personajes sin red:

| Tecla | Acción |
|:-----:|--------|
| `7` | Jugar como rata |
| `8` | Jugar como gato |
| `9` | Jugar como Dueño |
| `Retroceso` | Reiniciar quesos, trampas y ratas de prueba |
| `F9` | Calidad gráfica |

---

## Licencia

Pendiente de elegir. Si quieres que otros puedan usar o modificar el juego, añade un archivo `LICENSE` (por ejemplo, [MIT](https://choosealicense.com/licenses/mit/)).

---

## Autor

Proyecto de **Erik**. Hecho con Godot 4.
