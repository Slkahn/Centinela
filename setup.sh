#!/usr/bin/env bash
# ==========================================================
#  CENTINELA — instalador de herramientas locales
#  Se ejecuta dentro de Ubuntu (WSL). Idempotente: puedes
#  volver a lanzarlo cuando quieras para actualizar.
# ==========================================================
set -uo pipefail

G=$'\e[92m'; Y=$'\e[93m'; R=$'\e[91m'; C=$'\e[96m'; D=$'\e[90m'; B=$'\e[1m'; N=$'\e[0m'
ok(){   echo "  ${G}✔${N} $*"; }
bad(){  echo "  ${R}✘${N} $*"; }
warn(){ echo "  ${Y}!${N} $*"; }
step(){ echo; echo "${B}${C}▸ $*${N}"; }

export PATH="$HOME/.local/bin:$PATH"
export PIP_BREAK_SYSTEM_PACKAGES=1
BIN="$HOME/.local/bin"; mkdir -p "$BIN"

clear
cat <<'BANNER'
 ╔══════════════════════════════════════════════════════════╗
 ║        C E N T I N E L A  ·  instalador local           ║
 ╚══════════════════════════════════════════════════════════╝
BANNER
echo "${D} Instala: holehe · ignorant · maigret · sherlock · subfinder${N}"
echo "${D}          httpx · dnsx · phoneinfoga · exiftool · whois · dig${N}"
echo "${D} Tarda entre 3 y 10 minutos la primera vez.${N}"
echo

# ---------- 0. comprobaciones ----------
step "Comprobando el sistema"
if ! command -v apt-get >/dev/null; then
  bad "Esto no es Debian/Ubuntu. Abre Ubuntu en WSL y vuelve a ejecutarlo."; exit 1
fi
ok "Ubuntu detectado: $(. /etc/os-release && echo "$PRETTY_NAME")"

if ! curl -sf -m 15 -o /dev/null https://pypi.org 2>/dev/null; then
  warn "No hay internet o está muy lento. La instalación puede fallar."
fi

ARCH=$(uname -m)
case "$ARCH" in
  x86_64)  PD_ARCH="linux_amd64"; PI_ARCH="Linux_x86_64" ;;
  aarch64) PD_ARCH="linux_arm64"; PI_ARCH="Linux_arm64"  ;;
  *) PD_ARCH=""; warn "Arquitectura $ARCH no reconocida, me salto los binarios Go." ;;
esac

# ---------- 1. paquetes del sistema ----------
step "Paquetes base del sistema (te pedirá tu contraseña de Ubuntu)"
sudo apt-get update -qq
sudo apt-get install -y -qq \
  python3-pip python3-venv pipx git curl wget jq unzip zstd \
  whois dnsutils libimage-exiftool-perl ca-certificates \
  >/dev/null 2>&1 && ok "Paquetes base instalados" || bad "Fallo en apt (revisa tu conexión)"

pipx ensurepath >/dev/null 2>&1 || true

# ---------- 2. herramientas Python ----------
pyinstall(){          # nombre_pypi  comando  descripción
  local pkg="$1" cmd="$2" desc="$3"
  if command -v "$cmd" >/dev/null 2>&1; then
    pipx upgrade "$pkg" >/dev/null 2>&1 && ok "$cmd actualizado ${D}— $desc${N}" \
                                        || ok "$cmd ya instalado ${D}— $desc${N}"
  else
    if pipx install "$pkg" >/tmp/_osi.log 2>&1; then
      ok "$cmd instalado ${D}— $desc${N}"
    else
      bad "$cmd falló ${D}(detalle: tail /tmp/_osi.log)${N}"
    fi
  fi
}

step "Herramientas de personas, emails y teléfonos"
pyinstall maigret         maigret   "usuario en 3000+ sitios, informe HTML"
pyinstall holehe          holehe    "en qué servicios está registrado un email"
pyinstall ignorant        ignorant  "lo mismo para un teléfono"
pyinstall sherlock-project sherlock "segunda pasada de usernames"

# holehe/ignorant usan httpx y fallan si hay proxy SOCKS sin socksio
pipx inject holehe   socksio >/dev/null 2>&1 || true
pipx inject ignorant socksio >/dev/null 2>&1 || true

# ---------- 3. binarios de GitHub ----------
gh_asset(){           # repo  regex_del_asset
  curl -fsSL -m 25 "https://api.github.com/repos/$1/releases/latest" 2>/dev/null \
    | jq -r '.assets[]?.browser_download_url' 2>/dev/null | grep -iE "$2" | head -1
}
getzip(){             # comando  repo  regex  descripción
  local cmd="$1" repo="$2" rx="$3" desc="$4"
  command -v "$cmd" >/dev/null 2>&1 && { ok "$cmd ya instalado ${D}— $desc${N}"; return; }
  [ -z "$PD_ARCH" ] && return
  local url; url=$(gh_asset "$repo" "$rx")
  if [ -z "$url" ]; then bad "$cmd: no encontré la release ${D}(GitHub limitando peticiones?)${N}"; return; fi
  local tmp; tmp=$(mktemp -d)
  if curl -fsSL -m 180 -o "$tmp/a" "$url"; then
    case "$url" in
      *.zip)    unzip -oq "$tmp/a" -d "$tmp" ;;
      *.tar.gz) tar -xzf "$tmp/a" -C "$tmp"  ;;
    esac
    local f; f=$(find "$tmp" -type f -name "$cmd" | head -1)
    if [ -n "$f" ]; then install -m755 "$f" "$BIN/$cmd" && ok "$cmd instalado ${D}— $desc${N}"
    else bad "$cmd: el binario no venía en el paquete"; fi
  else
    bad "$cmd: no se pudo descargar"
  fi
  rm -rf "$tmp"
}

step "Herramientas de dominios e infraestructura"
getzip subfinder  projectdiscovery/subfinder "${PD_ARCH}\.zip$"    "enumera subdominios pasivamente"
getzip httpx      projectdiscovery/httpx     "${PD_ARCH}\.zip$"    "cuáles de esos subdominios están vivos"
getzip dnsx       projectdiscovery/dnsx      "${PD_ARCH}\.zip$"    "resolución DNS masiva"
getzip phoneinfoga sundowndev/phoneinfoga    "${PI_ARCH}\.tar\.gz$" "análisis de números de teléfono"

# ---------- 4. PATH permanente ----------
step "Dejando todo accesible"
for rc in "$HOME/.bashrc" "$HOME/.profile"; do
  [ -f "$rc" ] || touch "$rc"
  grep -q '.local/bin' "$rc" 2>/dev/null || echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$rc"
done
ok "PATH configurado en .bashrc y .profile"

# ---------- 5. resumen ----------
step "Resumen"
FALTAN=0
for t in maigret holehe ignorant sherlock subfinder httpx dnsx phoneinfoga exiftool whois dig jq curl; do
  if command -v "$t" >/dev/null 2>&1; then
    printf "  ${G}✔${N} %-14s %s\n" "$t" "${D}$(command -v "$t")${N}"
  else
    printf "  ${R}✘${N} %-14s ${D}no disponible${N}\n" "$t"; FALTAN=$((FALTAN+1))
  fi
done

echo
if [ "$FALTAN" -eq 0 ]; then
  echo "${G}${B} Todo listo.${N} Cierra esta ventana y abre ${B}2-INVESTIGAR.bat${N}"
else
  echo "${Y} Faltan $FALTAN herramientas.${N} El investigador funcionará igual,"
  echo "${D} simplemente se saltará los módulos que no tenga. Las que fallan casi${N}"
  echo "${D} siempre son los binarios de GitHub por límite de peticiones: espera${N}"
  echo "${D} una hora y vuelve a ejecutar este instalador.${N}"
fi
echo
