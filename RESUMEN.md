# Resumen de sesión
_Última actualización: 2026-11-29_

## Objetivo
App Android (Flutter) **Alerta Ya** (antes Te Recordaré / Recordame). Esta sesión: notas largas que se vean
enteras, y desde «Te quedaron N sin responder» ir directo a reprogramar. Última versión publicada: **4.6** (ejecución 101).

## Contexto clave
- Repo `afelixc/APP-TE-RECORDARE`, clonado en `/home/user/app-te-recordare`. Rama de trabajo `claude/busy-davinci-l0scft`
  (solo maquetas y este resumen). El usuario autoriza pasar a `main` cuando dice "subilo"/"dale".
  Cada push a `main` arma el APK (versión = (N − 55) / 10); el número sube aunque falle (la 3.0 falló y salió como 3.1).
- Reglas completas en `CLAUDE.md`. Antes de subir: `flutter analyze` y `flutter test`. Flutter no viene en el
  contenedor (ver resumen anterior: bajar 3.47.9 a `~/flutter`); esta sesión se subió sin probar local y se miró el armado
  en GitHub (API pública `api.github.com/repos/afelixc/APP-TE-RECORDARE/actions/runs`).
- **El usuario pide guardar siempre la versión anterior**: rama `respaldo-vX.Y` desde `main` antes de subir
  (hecho: `respaldo-v4.5`). Los APK viejos siguen en Releases.
- Maqueta de esta sesión: `docs/maqueta-ir-al-listado.html`, artefacto https://claude.ai/artifact/DvFgxt1pqCRVAywhWRfc84
- Archivos tocados: `lib/features/notebook/notebook_page.dart` (recuadro «Nota»), `lib/features/chat/missed_banner.dart`
  (botón `missed-reprogram-<id>`), `lib/features/reminders/reminders_screen.dart` (`RemindersScreen.openOverdue`),
  `lib/features/reminders/reminder_tile.dart` (fecha en `Marquee`).
- Usuario: no programador, rioplatense, letra grande en el teléfono; manda fotos; quiere ver una simulación antes.

## Decisiones tomadas
- Editar nota: el recuadro «Nota» crece con el texto hasta 70% de la pantalla y se desliza para arriba; Enter baja
  de renglón y se guarda mientras se escribe (`onChanged`; la prueba vieja usaba Enter y había fallado).
- Hoja «sin responder»: queda igual que antes (Hecho · 1 hora · Mañana · Ver después) + botoncito redondo de
  Reprogramar arriba a la derecha de cada recuadro → Listado › Pendientes › Pasados. El Listado no cambia en nada más.
- Listado: la fecha/hora nunca se corta; si no entra se desliza de derecha a izquierda (como los nombres de Notas).

## Hecho
- Versiones en `main`: 3.1 (nota larga entera), 4.6 (botón Reprogramar + fecha que se desliza). Armado OK.
- `CLAUDE.md` actualizado con ambas.

## En curso / Problemas abiertos
- Falta que el usuario pruebe la 4.6 en el teléfono (botón de la esquina y fecha deslizándose).

## Próximos pasos
1. Preguntar cómo quedó la 4.6 y corregir lo que pida (con fotos).
2. Para cambios visuales: maqueta/simulación primero, después respaldo `respaldo-vX.Y`, subir a `main` y vigilar el armado.
