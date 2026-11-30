#!/usr/bin/env bash
# Uso: agentes.sh            tabla de agentes: instalado, modelo por defecto, escala, para qué sirve
#      agentes.sh <agente>   además, lista sus modelos disponibles
source "$(dirname "$0")/comun.sh" ""
for f in "$DIR_SKILL"/agentes/*.sh; do
  n=$(basename "$f" .sh)
  [ -n "${1:-}" ] && [ "$(normalizar_agente "$1")" != "$n" ] && continue
  if salida=$(cargar_agente "$n" 2>&1); then estado="instalado"; else estado="NO: $salida"; fi
  cargar_agente "$n" >/dev/null 2>&1
  echo "■ $n — $estado"
  echo "  por defecto: ${MODELO_DEF:-el del CLI} · escala (+): ${ESCALA:-sin definir}"
  echo "  fuerte en: $FUERTE"
  if [ "$n" = labcron ]; then
    if [ -n "${1:-}" ]; then
      echo "  router:"
      bash "$DIR_SCRIPTS/labcron-llm.sh" estado 2>&1 | sed 's/^/    /'
    else
      echo "  router: estado bajo demanda (agentes.sh labcron)"
    fi
  fi
  if [ -n "${1:-}" ] && [ "$estado" = instalado ] && [ "$n" != labcron ]; then
    echo "  modelos:"
    agente_modelos 2>&1 | grep -v autotitle | sed 's/^/    /' | head -40
  fi
done
echo "Config personal: $CONFIG $([ -f "$CONFIG" ] && echo '(existe)' || echo '(no existe: ver config.ejemplo)')"
if command -v codex >/dev/null 2>&1; then
  version=$(codex --version 2>&1) || { echo "$version"; exit 1; }
  echo "Orquestador: codex ${version#codex-cli } · skill en $DIR_SKILL"
else
  echo "FALTA codex: npm i -g @openai/codex"
fi
