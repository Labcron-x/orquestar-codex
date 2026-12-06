#!/usr/bin/env bash
# Instala la skill orquestar-codex para una persona del equipo. Se corre en su propia terminal (bash / Git Bash):
#
#   git clone <url> ~/.codex/skills/orquestar-codex
#   bash ~/.codex/skills/orquestar-codex/instalar.sh [--agentes "agy opencode gemini-cli"] [--documentos] [--libreoffice]
# Si defines CODEX_HOME, clona en "$CODEX_HOME/skills/orquestar-codex".
#
# Hace: instala los CLI de agentes que falten; con --documentos, las librerías de Python y pandoc (~500 MB);
# con --libreoffice, además LibreOffice (~800 MB más: pasar a PDF y recalcular Excel). Configura en cada CLI los MCP
# (Playwright, Chrome DevTools, markitdown, Context7), las reglas deny y la skill de documentos,
# y crea tu config personal. Respalda cada archivo que toca como *.bak-orq. Se puede correr varias veces.
set -u
DIR_SKILL=$(cd "$(dirname "$0")" && pwd)
AGENTES="opencode gemini-cli"
DOCUMENTOS=0
LIBREOFFICE=0
LABCRON_ERROR=0
while [ $# -gt 0 ]; do
  case $1 in
    --agentes) [ $# -ge 2 ] || { echo 'Falta el valor de --agentes'; exit 2; }; AGENTES=$2; shift 2 ;;
    --documentos) DOCUMENTOS=1; shift ;;
    --libreoffice) DOCUMENTOS=1; LIBREOFFICE=1; shift ;;
    --sin-labcron) echo "AVISO: --sin-labcron ya no existe; Labcron LLM es obligatorio"; shift ;;
    *) echo "Opción desconocida: $1"; exit 2 ;;
  esac
done
for a in $AGENTES; do
  case $a in agy|opencode|gemini-cli) ;;
    *) echo "Agente desconocido: $a. Disponibles: agy opencode gemini-cli"; exit 2 ;;
  esac
done
paso() { printf '\n\033[1m▸ %s\033[0m\n' "$1"; }
falta() { ! command -v "$1" >/dev/null 2>&1; }
# programa <comando> <id de winget> <paquete apt> <argumentos de brew...>
programa() {
  local cmd=$1 id=$2 apt=$3; shift 3
  if command -v winget >/dev/null; then
    winget list --id "$id" -e >/dev/null 2>&1 || winget install --id "$id" -e --silent --accept-package-agreements --accept-source-agreements || exit 3
  elif command -v brew >/dev/null; then
    if falta "$cmd"; then brew install "$@" || exit 3; fi
  elif falta "$cmd"; then
    echo "Instala $apt con tu gestor de paquetes (p. ej. sudo apt install $apt)."
  fi
}

paso "Requisitos"
for c in git node npm; do falta $c && { echo "Falta $c: instálalo y vuelve a correr."; exit 2; }; done
echo "git, node y npm listos."
if [ $DOCUMENTOS = 1 ]; then
  PY=$(command -v python || command -v python3) || { echo "Falta Python 3: instálalo y vuelve a correr con --documentos."; exit 2; }
  echo "$("$PY" --version) listo para documentos."
fi

ESPERADO=${CODEX_HOME:-$HOME/.codex}/skills/orquestar-codex
if [ "$(cd "$ESPERADO" 2>/dev/null && pwd)" != "$DIR_SKILL" ]; then
  echo "AVISO: la skill debe quedar en $ESPERADO (está en $DIR_SKILL)."
fi

paso "Orquestador: Codex CLI"
if falta codex; then
  echo "FALTA codex: npm i -g @openai/codex"
  npm i -g @openai/codex || exit 3
fi

paso "CLI de agentes: $AGENTES"
for a in $AGENTES; do
  case $a in
    opencode)   if falta opencode; then npm i -g opencode-ai || exit 3; fi ;;
    gemini-cli) if falta gemini; then npm i -g @google/gemini-cli || exit 3; fi ;;
    agy)        falta agy && falta agy.exe && echo "agy: instala Antigravity CLI desde la web de Google Antigravity (no va por npm)." ;;
  esac
done

if [ $DOCUMENTOS = 1 ]; then
  paso "Librerías de documentos (Python)"
  "$PY" -m pip install -q pypdf pdfplumber reportlab python-docx openpyxl pandas python-pptx \
    "markitdown[all]" markitdown-mcp || exit 3
  echo "Listas."

  paso "pandoc"
  programa pandoc JohnMacFarlane.Pandoc pandoc pandoc

  if [ $LIBREOFFICE = 1 ]; then
    paso "LibreOffice (~800 MB)"
    programa soffice TheDocumentFoundation.LibreOffice libreoffice --cask libreoffice
  fi
fi

paso "Configurar los agentes (MCP, reglas deny, skill de documentos)"
if [ $DOCUMENTOS = 1 ]; then
  node "$DIR_SKILL/scripts/configurar-agentes.js" "$DIR_SKILL" --documentos || exit 3
else
  node "$DIR_SKILL/scripts/configurar-agentes.js" "$DIR_SKILL" || exit 3
fi

paso "Config personal"
CONFIG=${ORQ_CONFIG:-$HOME/.config/orquestar-codex/config}
if [ -f "$CONFIG" ]; then echo "Ya existe: $CONFIG"
else mkdir -p "$(dirname "$CONFIG")" && cp "$DIR_SKILL/config.ejemplo" "$CONFIG" && echo "Creada: $CONFIG (revisa la sección de permisos)"; fi
command -v setx >/dev/null && setx PYTHONUTF8 1 >/dev/null 2>&1

paso "Router Labcron LLM (obligatorio: decenas de proveedores gratis tras un solo endpoint)"
if bash "$DIR_SKILL/scripts/labcron-llm.sh" instalar; then LABCRON_OK=1
else
  LABCRON_ERROR=1
  echo "ERROR: el router no quedó listo. Reintenta con: bash $DIR_SKILL/scripts/labcron-llm.sh instalar"
fi

paso "Codex con el router Labcron"
CODEX_CFG=${CODEX_HOME:-$HOME/.codex}/config.toml
mkdir -p "$(dirname "$CODEX_CFG")"
FALTA_PROV=0
FALTA_PROFILE=0
if [ -f "$CODEX_CFG" ]; then
  grep -q '^\[model_providers\.labcron\]' "$CODEX_CFG" || FALTA_PROV=1
  grep -q '^\[profiles\.labcron\]' "$CODEX_CFG" || FALTA_PROFILE=1
else
  FALTA_PROV=1
  FALTA_PROFILE=1
fi
if [ "$FALTA_PROV" = 1 ] || [ "$FALTA_PROFILE" = 1 ]; then
  if [ -f "$CODEX_CFG" ]; then cp "$CODEX_CFG" "$CODEX_CFG.bak-orq"; fi
  if [ "$FALTA_PROV" = 1 ]; then
    cat >> "$CODEX_CFG" <<'EOF'

[model_providers.labcron]
name = "Labcron LLM"
base_url = "http://localhost:3001/v1"
env_key = "LABCRON_KEY"
wire_api = "responses"
EOF
    echo "Agregado [model_providers.labcron] a $CODEX_CFG"
  fi
  if [ "$FALTA_PROFILE" = 1 ]; then
    cat >> "$CODEX_CFG" <<'EOF'

[profiles.labcron]
model_provider = "labcron"
model = "auto:smart"
EOF
    echo "Agregado [profiles.labcron] a $CODEX_CFG"
  fi
else
  echo "Codex ya tiene el router Labcron en $CODEX_CFG"
fi

paso "Skills del equipo (skills/*)"
bash "$DIR_SKILL/scripts/instalar-skills.sh"

paso "Estado"
bash "$DIR_SKILL/scripts/agentes.sh"
cat <<'EOF'

Falta solo iniciar sesión una vez en cada CLI que vayas a usar (en tu terminal):
  opencode auth login   (opcional: los modelos opencode/* gratis no lo piden)
  gemini                (en la carpeta que contiene tus repos: Login with Google + Trust parent folder)
  codex login           (cuenta de ChatGPT)
  agy                   (cuenta de Google)
Después abre Codex en modo seguro:
  codex --sandbox workspace-write --ask-for-approval on-request
  o selecciona "Pedir aprobación" en la app.
La primera vez que Codex ejecute orq con permisos elevados, aprueba con "no volver a preguntar".
Documentos opcionales: vuelve a correr instalar.sh con --documentos (librerías de Python y pandoc) o con
--libreoffice (lo mismo más LibreOffice, ~800 MB más, para pasar a PDF y recalcular fórmulas de Excel).
Escribe: $orquestar-codex <lo que quieres hacer>
EOF
if [ "${LABCRON_SIN_PANEL:-}" = 1 ]; then
  echo "El panel Labcron se abre al terminar el instalador: ahí completas cuenta, keys y clave."
elif [ "${LABCRON_OK:-0}" = 1 ]; then
  cat <<EOF

Router Labcron LLM corriendo en http://localhost:3001. Para activarlo (una vez):
  1. En el panel que se abre ahora: crea tu cuenta local y en Keys agrega keys gratis de proveedores.
  2. Copia la clave unificada (freellmapi-...) y guárdala:
       bash $DIR_SKILL/scripts/labcron-llm.sh clave <clave>
  3. Comprueba: bash $DIR_SKILL/scripts/labcron-llm.sh prueba
EOF
  bash "$DIR_SKILL/scripts/labcron-llm.sh" panel >/dev/null 2>&1
fi
if [ "$LABCRON_ERROR" = 1 ]; then exit 1; fi
