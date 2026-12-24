# Cámara Prestada DX (`sm64coopdx-buddy-cam`)

Mod multijugador para **sm64coopdx** inspirado en el concepto de *"Mario 64, pero mi amigo controla la cámara"* (créditos de inspiración al video de Boludioses). Permite que un jugador lleve la cámara mientras otro juega, con detección automática de 2+ jugadores, robo de cámara, modo trípode frágil con efecto de grieta, cambio a Lakitu y avisos globales de respawn.

## Características

- **Detección automática de 2+ jugadores:** Espera en modo reposo si estás solo y se activa automáticamente cuando entra un segundo jugador.
- **Modo global y robo de cámara:** Cualquiera puede quitarle la cámara al dueño actual acercándose o usando comandos.
- **Modo trípode:** Planta la cámara en un punto del mapa; si alguien pasa atacando o corriendo rápido cerca, se cae, se inclina y muestra una **grieta** en pantalla.
- **Cambio automático a Lakitu:** Si el camarógrafo se desconecta, está en otro nivel/área o queda demasiado lejos, la vista vuelve a Lakitu.
- **Respawn con mensaje:** Si la cámara cae al vacío o ocurre un cambio importante, reaparece y muestra un aviso global en el HUD.

## Instalación

1. Descarga el archivo desde la rama `main`: [camara_prestada_dx.lua](https://github.com/anyelo888ra-ux/sm64coopdx-buddy-cam/blob/main/camara_prestada_dx.lua) (clic en *Download raw file* o copia el contenido).
2. Coloca `camara_prestada_dx.lua` dentro de la carpeta `mods/` de tu instalación de **sm64coopdx**.
3. Abre el juego, activa **Cámara Prestada DX** en el menú de mods y entra a una partida multijugador con al menos **2 jugadores**.

> Nota: Aún no hay un **Release** publicado; el enlace apunta directamente a `main`. Este repositorio **no** incluye ROMs ni archivos protegidos de Nintendo.

## Controles y comandos

| Acción | Botón / Comando | Quién puede usarlo |
| :--- | :--- | :--- |
| Plantar o recoger trípode | `L` | Dueño de la cámara |
| Robar cámara (cerca del dueño o trípode) | `B` | Otros jugadores |
| Robar cámara por chat | `/robar` | Cualquier jugador (con 2+ activos) |
| Colocar trípode por chat | `/tripode` | Dueño de la cámara |
| Volver a Lakitu por chat | `/lakitu` | Cualquier jugador |

## Estado del proyecto

- Versión inicial en `main` (un solo archivo `.lua` con sincronización vía `gGlobalSyncTable` y HUD en `DJUI`).
- Pendiente: publicar el primer **Release** (`v0.1.0` / `v1.0`), textura PNG real de grieta, sonidos al romper el lente y opción de bloquear robos en el host.

## Créditos y licencia

- Autor: `anyelo888ra-ux`
- Inspiración del concepto: video de **Boludioses** en YouTube.
- Revisa el archivo `LICENSE` (si agregas MIT u otra licencia abierta) antes de publicar releases.
