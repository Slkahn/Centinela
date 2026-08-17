#!/usr/bin/env bash
# ==========================================================
#  CENTINELA — investigador automático
#  Pide un dato, detecta qué es, lanza las herramientas que
#  correspondan y genera un informe HTML que se abre solo.
#  Solo recolección PASIVA por defecto.
# ==========================================================
set -uo pipefail
export PATH="$HOME/.local/bin:$PATH"
export PYTHONIOENCODING=utf-8
cd "$(dirname "$0")" 2>/dev/null || true

G=$'\e[92m'; Y=$'\e[93m'; R=$'\e[91m'; C=$'\e[96m'; M=$'\e[95m'; D=$'\e[90m'; B=$'\e[1m'; N=$'\e[0m'
TMO_SHORT=60; TMO_LONG=900
BASE_DIR="$(pwd)"
CASES="$BASE_DIR/casos"

have(){ command -v "$1" >/dev/null 2>&1; }
hr(){ echo "${D}────────────────────────────────────────────────────────────${N}"; }

# ==========================================================
#  PROTECCIÓN
# ==========================================================
PERFIL_DIR="$(pwd)/perfil-investigacion"
NAV=""
for p in "/mnt/c/Program Files/Google/Chrome/Application/chrome.exe" \
         "/mnt/c/Program Files (x86)/Google/Chrome/Application/chrome.exe" \
         "/mnt/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe" \
         "/mnt/c/Program Files/Microsoft/Edge/Application/msedge.exe"; do
  [ -f "$p" ] && NAV="$p" && break
done

# Abre URLs en el navegador AISLADO, nunca en el personal del usuario.
abrir_seguro(){
  [ $# -eq 0 ] && return
  if [ -n "$NAV" ]; then
    mkdir -p "$PERFIL_DIR"
    local wp; wp=$(wslpath -w "$PERFIL_DIR" 2>/dev/null)
    "$NAV" --user-data-dir="$wp" --no-first-run --no-default-browser-check \
           --disable-features=Translate --new-window "$@" >/dev/null 2>&1 &
    disown 2>/dev/null
  elif have explorer.exe; then
    for u in "$@"; do explorer.exe "$u" >/dev/null 2>&1; done
  fi
}

# Deja una imagen EN EL PORTAPAPELES de Windows para pegarla con Ctrl+V
copiar_imagen(){
  have powershell.exe || return 1
  local wp; wp=$(wslpath -w "$1" 2>/dev/null) || return 1
  powershell.exe -sta -NoProfile -Command \
    "Add-Type -AssemblyName System.Windows.Forms,System.Drawing; \
     \$i=[System.Drawing.Image]::FromFile('$wp'); \
     [System.Windows.Forms.Clipboard]::SetImage(\$i); \$i.Dispose()" >/dev/null 2>&1
}

# Comprobación de brechas: dos fuentes gratuitas y sin clave.
# Emite "• Nombre" por cada brecha, o "__LIMPIO__" si no hay ninguna.
brecha_check(){
  local email="$1" j
  # --- fuente 1: XposedOrNot (devuelve nombres de brechas) ---
  j=$(curl -fsSL -m 20 -A "Mozilla/5.0" "https://api.xposedornot.com/v1/check-email/$email" 2>/dev/null)
  if [ -n "$j" ]; then
    if echo "$j" | grep -qi '"breaches"'; then
      echo "$j" | jq -r '.breaches[]?[]? // empty' 2>/dev/null | grep . | sed 's/^/• /' | sort -u
      [ "${PIPESTATUS[0]:-1}" = 0 ] && return
    fi
    if echo "$j" | grep -qiE '"Error"\s*:\s*"Not found"|not found'; then
      echo "__LIMPIO__"; return
    fi
  fi
  # --- fuente 2: LeakCheck público (devuelve fuentes) ---
  j=$(curl -fsSL -m 20 -A "Mozilla/5.0" "https://leakcheck.io/api/public?check=$email" 2>/dev/null)
  if [ -n "$j" ]; then
    local found; found=$(echo "$j" | jq -r '.found // empty' 2>/dev/null)
    if [ "$found" = "0" ]; then echo "__LIMPIO__"; return; fi
    if echo "$j" | grep -q '"sources"'; then
      echo "$j" | jq -r '.sources[]? | (.name // .) | tostring' 2>/dev/null | grep . | sed 's/^/• /' | sort -u
      return
    fi
  fi
  # sin respuesta útil de ninguna fuente
  echo "__ERROR__"
}

# ¿Es un número público de SMS gratis (= desechable)?
# Consulta en vivo las webs de recepción de SMS más usadas y busca el número.
# Un acierto es DEFINITIVO: si está listado ahí, no es de una persona.
sms_check(){
  local cc="$1" num="$2"
  local full="$cc$num"
  # variantes (sin el +, que da problemas en regex; la subcadena ya lo cubre)
  local vary="$full|$num"
  # webs públicas de SMS (páginas que listan sus números activos)
  local sitios=(
    "receive-smss.com|https://receive-smss.com/sms/$full/"
    "sms-online.co|https://sms-online.co/receive-free-sms/$full"
    "receivesms.co|https://www.receivesms.co/es/$full/"
    "receive-sms-online.info|https://receive-sms-online.info/"
    "sms24.me|https://sms24.me/en/numbers/$full"
    "quackr.io|https://quackr.io/temporary-numbers/$cc"
    "receive-sms.cc|https://www.receive-sms.cc/"
    "freephonenum.com|https://freephonenum.com/"
    "smstome.com|https://smstome.com/"
    "receivesmsonline.net|https://receivesmsonline.net/"
  )
  local hits=0 s nombre url body
  : > "$RAW/sms.txt"
  mkdir -p "$RAW/sms_paginas"
  for s in "${sitios[@]}"; do
    nombre="${s%%|*}"; url="${s#*|}"
    body=$(curl -fsSL -m 8 -A "Mozilla/5.0" "$url" 2>/dev/null)
    if [ -n "$body" ] && echo "$body" | grep -qE "$vary"; then
      echo "$nombre|$url" >> "$RAW/sms.txt"
      # guardar la página tal cual, para extraer los mensajes después
      printf '%s' "$body" > "$RAW/sms_paginas/${nombre}.html"
      hits=$((hits+1))
    fi
  done
  echo "$hits"
}

# ¿Con qué cara sale este ordenador a internet ahora mismo?
chequeo_salida(){
  local j ip pais isp tipo
  SALIDA_OK=0; SALIDA_TXT="no comprobada"

  # --- 1. ¿resuelve DNS? ---
  if ! getent hosts one.one.one.one >/dev/null 2>&1 && ! getent hosts example.com >/dev/null 2>&1; then
    echo "  ${R}✘ Ubuntu no resuelve nombres de dominio (DNS roto).${N}"
    echo "  ${D}  Causa casi segura: la VPN ha cortado la red de WSL.${N}"
    echo "  ${Y}  → Cierra esto y ejecuta  4-RED-Y-VPN.bat${N}"
    SALIDA_TXT="DNS roto en WSL"; return
  fi

  # --- 2. ¿hay salida a internet? varias fuentes por si alguna bloquea VPNs ---
  j=$(curl -fsSL -m 10 "https://ipwho.is/" 2>/dev/null)
  if [ -n "$j" ] && [ "$(echo "$j" | jq -r '.success // "true"')" != "false" ]; then
    ip=$(echo "$j"   | jq -r '.ip // empty')
    pais=$(echo "$j" | jq -r '.country // "?"')
    isp=$(echo "$j"  | jq -r '.connection.isp // .connection.org // "?"')
    tipo=$(echo "$j" | jq -r '.connection.type // "?"')
  fi
  if [ -z "${ip:-}" ]; then
    j=$(curl -fsSL -m 10 "https://ipinfo.io/json" 2>/dev/null)
    ip=$(echo "$j"   | jq -r '.ip // empty' 2>/dev/null)
    pais=$(echo "$j" | jq -r '.country // "?"' 2>/dev/null)
    isp=$(echo "$j"  | jq -r '.org // "?"' 2>/dev/null)
    tipo="?"
  fi
  if [ -z "${ip:-}" ]; then
    ip=$(curl -fsSL -m 10 "https://api.ipify.org" 2>/dev/null)
    pais="?"; isp="?"; tipo="?"
  fi

  if [ -z "${ip:-}" ]; then
    echo "  ${R}✘ Ubuntu resuelve DNS pero no llega a internet.${N}"
    echo "  ${D}  La VPN está bloqueando el tráfico de WSL.${N}"
    echo "  ${Y}  → Cierra esto y ejecuta  4-RED-Y-VPN.bat${N}"
    SALIDA_TXT="sin salida desde WSL"; return
  fi

  SALIDA_TXT="$ip · $pais · $isp"
  # Mullvad, Proton y demás salen como hosting/business.
  if [ "$tipo" = "hosting" ] || [ "$tipo" = "business" ] || echo "$isp" | grep -qiE 'mullvad|proton|nord|ovpn|ivpn|cloudflare|m247|31173|datapacket|tefincom'; then
    echo "  ${G}⛊ Sales por: $ip ($pais) — $isp${N}"
    echo "  ${G}  Es VPN o servidor. Ubuntu también va por el túnel. Correcto.${N}"
    SALIDA_OK=1
  else
    echo "  ${Y}⚠ Sales por: $ip ($pais) — $isp${N}"
    echo "  ${Y}  Esto parece una conexión doméstica real.${N}"
    echo "  ${D}  Si tienes la VPN encendida en Windows, entonces Ubuntu NO${N}"
    echo "  ${D}  está pasando por ella: tus herramientas salen por tu IP.${N}"
    echo "  ${Y}  → Arréglalo con  4-RED-Y-VPN.bat${N}"
    SALIDA_OK=0
  fi
}

banner(){ clear; cat <<BANNER
${C}${B} ╔══════════════════════════════════════════════════════════╗
 ║        C E N T I N E L A   ·   investigación auto        ║
 ╚══════════════════════════════════════════════════════════╝${N}
BANNER
}

# ---------- detección del tipo de dato ----------
detect(){
  local v="$1"
  [[ "$v" =~ ^0x[a-fA-F0-9]{40}$ ]]                            && { echo wallet;  return; }
  [[ "$v" =~ ^T[A-Za-z1-9]{33}$ ]]                             && { echo wallet;  return; }
  [[ "$v" =~ ^(bc1[a-z0-9]{25,62}|[13][a-km-zA-HJ-NP-Z1-9]{25,34})$ ]] && { echo wallet; return; }
  [[ "$v" =~ ^[^@[:space:]]+@[^@[:space:]]+\.[a-zA-Z]{2,}$ ]]  && { echo email;   return; }
  [[ "$v" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]                  && { echo ip;      return; }
  [[ "$v" =~ ^\+?[0-9][0-9\ \(\)\.-]{6,}$ ]]                   && { echo phone;   return; }
  [[ -f "$v" ]]                                                && { echo file;    return; }
  [[ "$v" =~ ^(https?://)?([a-zA-Z0-9_-]+\.)+[a-zA-Z]{2,}(/.*)?$ ]] && { echo domain; return; }
  [[ "$v" == *" "* ]]                                          && { echo name;    return; }
  echo username
}
nombre_tipo(){ case "$1" in
  email) echo "email";; ip) echo "dirección IP";; phone) echo "teléfono";;
  domain) echo "dominio";; username) echo "nombre de usuario";;
  wallet) echo "wallet cripto";; file) echo "archivo local";;
  name) echo "nombre de persona o empresa";; esac; }

# ---------- informe ----------
esc(){ sed -r 's/\x1B\[[0-9;]*[a-zA-Z]//g' \
  | grep -vE '^[[:space:]]*[0-9]+%\|' \
  | grep -vE 'BTC Donations|@palenath|github\.com/megadose|Patreon|^\[♥\]|DB auto-update|Support Maigret|You can run search by full list' \
  | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }
sec(){  # titulo  archivo  [nota]
  local t="$1" f="$2" nota="${3:-}"
  [ -s "$f" ] || return 0
  { echo "<section><h2>$t</h2>"
    [ -n "$nota" ] && echo "<p class=nota>$nota</p>"
    echo "<pre>"; esc < "$f"; echo "</pre></section>"; } >> "$REPORT"
}
raw(){ echo "$*" >> "$REPORT"; }
LINKS=""
lnk(){ LINKS="$LINKS<a href=\"$2\" target=\"_blank\">$1</a>"; }

informe_inicio(){
  cat > "$REPORT" <<HTML
<!DOCTYPE html><html lang="es"><head><meta charset="utf-8">
<title>CENTINELA · Informe · $TARGET</title><style>
:root{--bg:#0b0f14;--bg2:#11161d;--line:#232c38;--fg:#dfe7f0;--dim:#8b9bb0;--acc:#3ddc97;--acc2:#4aa8ff}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--fg);font:14px/1.6 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif}
.w{max-width:1080px;margin:0 auto;padding:34px 22px 70px}
h1{font-size:23px;margin:0 0 4px}
h1 span{color:var(--acc);font-family:ui-monospace,Consolas,monospace}
.meta{color:var(--dim);font-size:12.5px;margin-bottom:26px;font-family:ui-monospace,Consolas,monospace}
section{background:var(--bg2);border:1px solid var(--line);border-radius:11px;padding:15px 18px;margin-bottom:13px}
h2{font-size:14.5px;margin:0 0 9px;color:var(--acc)}
pre{background:#070a0e;border:1px solid var(--line);border-radius:8px;padding:12px;overflow-x:auto;
    font:12px/1.5 ui-monospace,Consolas,monospace;white-space:pre-wrap;word-break:break-word;margin:0;max-height:560px}
p.nota{color:var(--dim);font-size:12px;margin:-4px 0 9px}
.links a{display:inline-block;background:#161d26;border:1px solid var(--line);color:var(--acc2);
    padding:6px 11px;border-radius:7px;margin:0 5px 6px 0;font-size:12.5px;text-decoration:none}
.links a:hover{border-color:var(--acc);color:var(--acc)}
.warn{border-left:3px solid #ffb454;background:rgba(255,180,84,.06);padding:12px 15px;
    border-radius:0 9px 9px 0;color:var(--dim);font-size:12.5px;margin-bottom:13px}
.warn b{color:#ffb454}
.leyenda{background:var(--bg2);border:1px solid var(--line);border-radius:11px;
    padding:14px 17px;margin-bottom:16px;font-size:12.8px;color:var(--dim)}
.leyenda>b{color:var(--fg);font-size:13.5px}
.lg{margin-top:8px;line-height:1.5}
.lg b{color:var(--fg)}
.tag{display:inline-block;font-size:9.5px;font-weight:700;letter-spacing:.6px;padding:2px 7px;
    border-radius:4px;margin-right:7px;vertical-align:1px;font-family:ui-monospace,Consolas,monospace}
.tag.find{background:rgba(61,220,151,.14);color:var(--acc);border:1px solid rgba(61,220,151,.35)}
.tag.srch{background:rgba(74,168,255,.12);color:var(--acc2);border:1px solid rgba(74,168,255,.35)}
h2 .tag{vertical-align:2px}
.grupo{margin-bottom:14px}
.grupo h3{font-size:12.5px;margin:0 0 3px;color:var(--fg)}
.grupo p{margin:0 0 7px;font-size:11.8px;color:var(--dim)}
.paso{display:flex;gap:12px;align-items:flex-start;background:#0d1219;border:1px solid var(--line);
    border-radius:9px;padding:12px 14px;margin-bottom:8px;font-size:12.7px;color:var(--dim)}
.paso b{color:var(--fg)} .paso code{background:#070a0e;padding:1px 5px;border-radius:4px;font-size:11.5px}
.paso .num{flex:0 0 25px;height:25px;line-height:25px;text-align:center;border-radius:50%;
    background:rgba(74,168,255,.14);color:var(--acc2);font-weight:700;font-size:12.5px;
    font-family:ui-monospace,Consolas,monospace}
.paso.ruidoso{border-color:#4a3a20;background:rgba(255,180,84,.05)}
.paso.ruidoso .num{background:rgba(255,180,84,.15);color:#ffb454}
.paso.verde{border-color:rgba(61,220,151,.3);background:rgba(61,220,151,.05)}
.paso.verde .num{background:rgba(61,220,151,.15);color:var(--acc)}
.tag.man{background:rgba(255,180,84,.12);color:#ffb454;border:1px solid rgba(255,180,84,.35)}
footer{color:#5f7086;font-size:11.5px;text-align:center;margin-top:32px;border-top:1px solid var(--line);padding-top:16px}
</style></head><body><div class="w">
<h1>CENTINELA · <span>$TARGET</span></h1>
<div class="meta">Tipo: $(nombre_tipo "$TIPO") &nbsp;·&nbsp; $(date '+%d/%m/%Y %H:%M:%S') &nbsp;·&nbsp; recolección pasiva<br>
Motivo declarado: <b style="color:#dfe7f0">${MOTIVO:-no indicado}</b> &nbsp;·&nbsp; Salida a internet: ${SALIDA_TXT:-no comprobada}</div>
<div class="leyenda">
<b>Cómo leer este informe.</b> Hay dos clases de contenido y no significan lo mismo:
<div class="lg"><span class="tag find">HALLAZGO</span> Algo que las herramientas <b>han encontrado de verdad</b>. Esto es información.</div>
<div class="lg"><span class="tag srch">BÚSQUEDA</span> Un enlace <b>preparado para que lo pinches tú</b>. Todavía no ha encontrado nada: es una consulta lista para lanzar. Si no la abres, no pasa nada.</div>
<div style="margin-top:9px;color:#8b9bb0">Y ojo: un hallazgo significa "existe una cuenta con este identificador", no "es esta persona". Los alias y los números se reutilizan, se venden y se heredan. Dos fuentes independientes o no es un hallazgo.</div>
</div>
HTML
}
informe_fin(){
  { echo "<section><h2><span class='tag srch'>BÚSQUEDA</span>Continuar a mano en el navegador</h2>"
    echo "<p class=nota>Herramientas que no tienen versión automática. Cada botón abre esa web con tu objetivo ya escrito en su buscador.</p>"
    echo "<div class=links>$LINKS</div></section>"
    echo "<footer>Generado por CENTINELA · $(date '+%Y-%m-%d %H:%M') · datos crudos en <code>$(basename "$CASE")/raw/</code></footer>"
    echo "</div></body></html>"; } >> "$REPORT"
}

# ---------- ejecución de herramientas ----------
run(){   # titulo  slug  timeout  comando...
  local t="$1" s="$2" to="$3"; shift 3
  if ! have "$1"; then printf "  ${D}○ %-32s no instalado${N}\n" "$t"; return; fi
  printf "  ${Y}▸${N} %-32s" "$t"
  timeout "$to" "$@" > "$RAW/$s.txt" 2>&1
  local rc=$?
  local n; n=$(wc -l < "$RAW/$s.txt" 2>/dev/null || echo 0)
  case $rc in
    0)   printf "\r\e[K  ${G}✔${N} %-32s ${D}%s líneas${N}\n" "$t" "$n" ;;
    124) printf "\r\e[K  ${Y}⏱${N} %-32s ${D}cortado por tiempo${N}\n" "$t" ;;
    *)   printf "\r\e[K  ${Y}✔${N} %-32s ${D}%s líneas (rc=%s)${N}\n" "$t" "$n" "$rc" ;;
  esac
}
runsh(){ # titulo  slug  timeout  "cadena de shell"
  local t="$1" s="$2" to="$3" cmd="$4"
  printf "  ${Y}▸${N} %-32s" "$t"
  timeout "$to" bash -c "$cmd" > "$RAW/$s.txt" 2>&1
  local rc=$?
  local n; n=$(wc -l < "$RAW/$s.txt" 2>/dev/null || echo 0)
  if [ "$rc" = 124 ]; then printf "\r\e[K  ${Y}⏱${N} %-32s ${D}cortado por tiempo${N}\n" "$t"
  elif [ "$n" -gt 0 ]; then printf "\r\e[K  ${G}✔${N} %-32s ${D}%s líneas${N}\n" "$t" "$n"
  else printf "\r\e[K  ${D}○${N} %-32s ${D}sin resultados${N}\n" "$t"; fi
}

# ==========================================================
#  MÓDULOS
# ==========================================================
mod_email(){
  local dom="${TARGET#*@}" user="${TARGET%@*}"

  # --- comprobación de brechas (gratis, sin clave) ---
  printf "  ${Y}▸${N} %-32s" "brechas de datos"
  brecha_check "$TARGET" > "$RAW/brechas.txt" 2>/dev/null
  local nb; nb=$(grep -c '^• ' "$RAW/brechas.txt" 2>/dev/null || echo 0)
  if grep -q '^__LIMPIO__' "$RAW/brechas.txt"; then
    printf "\r\e[K  ${G}✔${N} %-32s ${G}sin brechas conocidas${N}\n" "brechas de datos"
  elif [ "$nb" -gt 0 ]; then
    printf "\r\e[K  ${R}✔${N} %-32s ${R}${B}en $nb brecha(s)${N}\n" "brechas de datos"
  else
    printf "\r\e[K  ${D}○${N} %-32s ${D}no se pudo comprobar${N}\n" "brechas de datos"
  fi

  run "holehe · servicios registrados" holehe $TMO_LONG \
      holehe "$TARGET" --only-used --no-color --no-clear
  run "maigret · alias «$user»"        maigret $TMO_LONG \
      maigret "$user" --no-progressbar --timeout 12 --dns-resolver threaded $MAIGRET_SEL -H -fo "$RAW/maigret"
  run "whois del dominio"              whois  $TMO_SHORT whois "$dom"
  runsh "registros DNS"                dns    $TMO_SHORT \
      "for r in A MX TXT NS; do echo \"--- \$r\"; dig +short @1.1.1.1 \$r '$dom' || dig +short @8.8.8.8 \$r '$dom'; done"
  runsh "certificados (crt.sh)"        crtsh  120 \
      "curl -fsSL 'https://crt.sh/?q=%25.$dom&output=json' | jq -r '.[].name_value' | tr ',' '\n' | sed 's/^\*\.//' | sort -u | head -200"

  # --- informe de brechas ---
  if grep -q '^__LIMPIO__' "$RAW/brechas.txt" 2>/dev/null; then
    raw "<section><h2><span class='tag find'>HALLAZGO</span>Brechas de datos</h2><p class=nota>Este email <b style='color:#3ddc97'>no aparece</b> en ninguna filtración pública conocida. Buena señal, pero no es garantía absoluta: hay brechas que nunca se hacen públicas.</p></section>"
  elif [ "$nb" -gt 0 ] 2>/dev/null; then
    { echo "<section><h2><span class='tag find'>HALLAZGO</span>Brechas de datos — aparece en $nb</h2>"
      echo "<p class=nota>Este email se filtró en las brechas de abajo. <b>Qué significa para ti:</b> si es tu email, cambia la contraseña de esos servicios y de cualquier sitio donde la repitieras, y activa verificación en dos pasos. Si investigas a otra persona, te dice en qué servicios tenía cuenta.</p><pre>"
      grep '^• ' "$RAW/brechas.txt" | sed 's/^• //' | esc
      echo "</pre></section>"; } >> "$REPORT"
  fi

  # --- holehe: listar SOLO los sitios encontrados, o decir claramente que 0 ---
  local hsites htotal
  hsites=$(sed -r 's/\x1B\[[0-9;]*[a-zA-Z]//g; s/\r//g' "$RAW/holehe.txt" 2>/dev/null | grep -E '^\[\+\] [a-z0-9.-]+\.[a-z]{2,}' | sed -E 's/^\[\+\] //' | sort -u)
  htotal=$(grep -oE '[0-9]+ websites checked' "$RAW/holehe.txt" 2>/dev/null | grep -oE '^[0-9]+' | head -1)
  if [ -n "$hsites" ]; then
    { echo "<section><h2><span class='tag find'>HALLAZGO</span>holehe — cuentas encontradas con este email</h2>"
      echo "<p class=nota>El email <b>tiene cuenta</b> en estos servicios (de ${htotal:-los} comprobados). Cada uno es un sitio donde alguien se registró con esa dirección.</p><pre>"
      echo "$hsites" | esc
      echo "</pre></section>"; } >> "$REPORT"
  else
    raw "<section><h2><span class='tag find'>holehe — cuentas por email</h2><p class=nota><b>Cero cuentas encontradas</b> en los ${htotal:-121} servicios que comprueba holehe. Esto <b>no</b> significa que el email no se use: holehe solo mira una lista concreta de webs y hoy tiene muchos módulos rotos que dan falsos negativos. Mira las secciones de <b>maigret</b> y <b>brechas</b>, y los enlaces de abajo.</p></section>"
  fi

  # --- maigret: listar perfiles encontrados, o decir que 0 ---
  local mprofiles
  mprofiles=$(sed -r 's/\x1B\[[0-9;]*[a-zA-Z]//g; s/\r//g' "$RAW/maigret.txt" 2>/dev/null \
    | grep -E '^\[\+\] [^:]+: https?://' | grep -viE 'MAIGRET|Using sites database|Email used' | sed -E 's/^\[\+\] //')
  if [ -n "$mprofiles" ]; then
    { echo "<section><h2><span class='tag find'>HALLAZGO</span>maigret — perfiles con el alias «$user»</h2>"
      echo "<p class=nota>Perfiles que existen con ese nombre de usuario. <b>Que exista no prueba que sea la misma persona</b>: entra y verifica foto, fechas y contenido antes de darlo por bueno.</p><pre>"
      echo "$mprofiles" | esc
      echo "</pre></section>"; } >> "$REPORT"
  else
    raw "<section><h2><span class='tag find'>maigret — perfiles por alias</h2><p class=nota><b>Ningún perfil encontrado</b> con el alias «$user». Si maigret falló por DNS mira la ventana; si completó, es que ese alias no está registrado en los sitios comprobados. Prueba el modo profundo (opción «p») o variantes del nombre.</p></section>"
  fi
  sec "WHOIS del dominio $dom" "$RAW/whois.txt"
  sec "DNS de $dom" "$RAW/dns.txt"
  sec "Subdominios vía certificados" "$RAW/crtsh.txt"

  lnk "Have I Been Pwned"  "https://haveibeenpwned.com/account/$TARGET"
  lnk "Epieos"             "https://epieos.com/?q=$TARGET"
  lnk "Intelligence X"     "https://intelx.io/?s=$TARGET"
  lnk "EmailRep"           "https://emailrep.io/$TARGET"
  lnk "GitHub commits"     "https://github.com/search?q=%22$TARGET%22&type=commits"
  lnk "Google exacto"      "https://www.google.com/search?q=%22$TARGET%22"
  lnk "WhatsMyName ($user)" "https://whatsmyname.app/?q=$user"
}

mod_username(){
  run "maigret · perfiles"          maigret  $TMO_LONG \
      maigret "$TARGET" --no-progressbar --timeout 12 --dns-resolver threaded $MAIGRET_SEL -H -fo "$RAW/maigret"
  run "sherlock · segunda pasada"   sherlock $TMO_LONG \
      sherlock "$TARGET" --print-found --no-color --local --timeout 12 --folderoutput "$RAW/sherlock"

  # --- maigret: perfiles encontrados ---
  local mprofiles
  mprofiles=$(sed -r 's/\x1B\[[0-9;]*[a-zA-Z]//g; s/\r//g' "$RAW/maigret.txt" 2>/dev/null \
    | grep -E '^\[\+\] [^:]+: https?://' | grep -viE 'MAIGRET|Using sites database' | sed -E 's/^\[\+\] //')
  if [ -n "$mprofiles" ]; then
    { echo "<section><h2><span class='tag find'>HALLAZGO</span>maigret — perfiles encontrados</h2>"
      echo "<p class=nota>Cada línea es un perfil que existe con ese nombre. <b>Que exista no prueba que sea la misma persona</b>: verifica foto, fechas y contenido. Clic en un perfil del mapa lo abre.</p><pre>"
      echo "$mprofiles" | esc
      echo "</pre></section>"; } >> "$REPORT"
  else
    raw "<section><h2><span class='tag find'>maigret — perfiles</h2><p class=nota><b>Ningún perfil encontrado.</b> Si maigret falló por DNS, mira la ventana; si completó, ese alias no está en los sitios comprobados. Prueba el modo profundo o variantes del nombre (user1, _user, user.oficial).</p></section>"
  fi
  # --- sherlock: perfiles encontrados ---
  local ssites
  ssites=$(grep -oE 'https?://\S+' "$RAW/sherlock.txt" 2>/dev/null | sort -u)
  if [ -n "$ssites" ]; then
    { echo "<section><h2><span class='tag find'>HALLAZGO</span>sherlock — confirmación cruzada</h2>"
      echo "<p class=nota>Sherlock cubre menos sitios pero con menos falsos positivos. Lo que sale <b>aquí y también en maigret</b> es lo más sólido.</p><pre>"
      echo "$ssites" | esc
      echo "</pre></section>"; } >> "$REPORT"
  fi

  # ============================================================
  #  PIVOTE REAL: nick → correos candidatos → registros + brechas
  #  Esto es lo que de verdad "saca correos y credenciales".
  # ============================================================
  local u="${TARGET#@}"
  local provs="gmail.com hotmail.com outlook.com yahoo.com proton.me icloud.com"
  local correos_hit="" brechas_hit=""
  echo "  ${Y}▸${N} probando correos candidatos de «$u»..."
  for p in $provs; do
    local email="$u@$p"
    # ¿registrado en algún servicio? (holehe, solo usados)
    local hh
    hh=$(timeout 90 holehe "$email" --only-used --no-color --no-clear 2>/dev/null \
         | sed -r 's/\x1B\[[0-9;]*[a-zA-Z]//g; s/\r//g' | grep -E '^\[\+\] [a-z0-9.-]+\.[a-z]{2,}' | sed -E 's/^\[\+\] //' | sort -u)
    # ¿en brechas? (gratis, sin clave)
    local bc
    bc=$(brecha_check "$email" 2>/dev/null | grep '^• ' | sed 's/^• //')
    if [ -n "$hh" ]; then
      correos_hit="$correos_hit\n<b>$email</b> — registrado en: $(echo "$hh" | tr '\n' ' ')"
      printf "\r\e[K  ${G}✔${N} %s ${G}registrado${N}\n" "$email"
    fi
    if [ -n "$bc" ] && [ "$bc" != "__ERROR__" ] && ! echo "$bc" | grep -q __LIMPIO__; then
      brechas_hit="$brechas_hit\n<b>$email</b> — en brechas: $(echo "$bc" | tr '\n' ', ')"
    fi
  done
  printf "\r\e[K"

  if [ -n "$correos_hit" ] || [ -n "$brechas_hit" ]; then
    { echo "<section><h2><span class='tag find'>HALLAZGO</span>Pivote de correos — a partir del alias «$u»</h2>"
      echo "<p class=nota>Probé <code>$u@</code> con los proveedores más comunes y comprobé de verdad cuáles están registrados en algún servicio o aparecen en filtraciones. <b>Un acierto conecta el alias con un correo real y con dónde lo usa.</b> Verifícalo, pero esta es la pista fuerte.</p><pre>"
      [ -n "$correos_hit" ] && printf "%b\n" "REGISTRADOS:$correos_hit"
      [ -n "$brechas_hit" ] && printf "%b\n" "\nEN BRECHAS:$brechas_hit"
      echo "</pre></section>"; } >> "$REPORT"
  else
    raw "<section><h2><span class='tag find'>Pivote de correos</h2><p class=nota>Ninguno de los correos candidatos (<code>$u@gmail.com</code>, etc.) dio registro ni brecha. Puede que use un correo distinto del alias, o que las herramientas no tengan salida a internet (revisa el DNS con ARREGLAR-DNS.bat si TODO sale vacío).</p></section>"
  fi

  lnk "WhatsMyName"   "https://whatsmyname.app/?q=$TARGET"
  lnk "GitHub"        "https://github.com/search?q=$TARGET&type=users"
  lnk "Reddit"        "https://www.reddit.com/user/$TARGET"
  lnk "X / Twitter"   "https://x.com/$TARGET"
  lnk "Instagram"     "https://www.instagram.com/$TARGET/"
  lnk "TikTok"        "https://www.tiktok.com/@$TARGET"
  lnk "Telegram"      "https://tgstat.com/search?q=$TARGET"
  lnk "Google exacto" "https://www.google.com/search?q=%22$TARGET%22"
}

mod_phone(){
  local limpio="${TARGET//[^0-9+]/}" cc num
  if [[ "$limpio" == +* ]]; then
    cc=$(echo "$limpio" | sed -E 's/^\+([0-9]{1,3}).*/\1/'); num="${limpio#+$cc}"
  else
    cc="$CC_DEFAULT"; num="${limpio#+}"; num="${num#$cc}"
  fi
  echo "${D}    prefijo país: $cc · número: $num${N}"
  run "ignorant · servicios registrados" ignorant $TMO_LONG \
      ignorant "$cc" "$num" --no-color --no-clear
  run "phoneinfoga · análisis"           phoneinfoga $TMO_LONG \
      phoneinfoga scan -n "+$cc$num"

  # --- ¿número público de SMS? comprobación automática ---
  printf "  ${Y}▸${N} %-32s" "¿número de SMS público?"
  SMSHITS=$(sms_check "$cc" "$num")
  if [ "${SMSHITS:-0}" -gt 0 ]; then
    printf "\r\e[K  ${R}✔${N} %-32s ${R}${B}¡SÍ! en $SMSHITS web(s) — es desechable${N}\n" "¿número de SMS público?"
  else
    printf "\r\e[K  ${G}✔${N} %-32s ${G}no aparece como público${N}\n" "¿número de SMS público?"
  fi

  # sección del informe + copia limpia de los mensajes
  if [ "${SMSHITS:-0}" -gt 0 ]; then
    MENSAJES="$CASE/mensajes-sms.html"
    python3 - "$RAW/sms.txt" "$RAW/sms_paginas" "$MENSAJES" "$TARGET" >> "$REPORT" 2>/dev/null <<'PY'
import sys, re, html, os
lista, dircap, salida, target = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
def strip_html(h):
    h = re.sub(r'(?is)<(script|style|head|nav|footer|svg).*?</\1>', ' ', h)
    h = re.sub(r'(?i)<br\s*/?>', '\n', h)
    h = re.sub(r'(?i)</(p|div|tr|li|h[1-6])>', '\n', h)
    h = re.sub(r'<[^>]+>', ' ', h)
    h = html.unescape(h)
    lines = [re.sub(r'[ \t]+', ' ', ln).strip() for ln in h.splitlines()]
    return [l for l in lines if l]

sitios = []
for ln in open(lista, encoding='utf-8', errors='replace'):
    ln = ln.strip()
    if '|' in ln: sitios.append(ln.split('|', 1))

# --- copia limpia independiente (mensajes-sms.html) ---
CSS = "body{background:#0b0f14;color:#dfe7f0;font:14px/1.6 -apple-system,Segoe UI,Roboto,sans-serif;max-width:820px;margin:0 auto;padding:26px}h1{font-size:20px}h1 span{color:#3ddc97;font-family:monospace}h2{font-size:15px;color:#4aa8ff;border-bottom:1px solid #232c38;padding-bottom:5px;margin-top:26px}.msg{background:#11161d;border:1px solid #232c38;border-left:3px solid #3ddc97;border-radius:0 8px 8px 0;padding:9px 13px;margin:7px 0;font-size:13px;white-space:pre-wrap}a{color:#4aa8ff}.warn{color:#8b9bb0;font-size:12.5px;border-left:3px solid #ffb454;background:rgba(255,180,84,.06);padding:11px 14px;border-radius:0 8px 8px 0}"
out = ["<!DOCTYPE html><meta charset=utf-8><title>Mensajes SMS · %s</title><style>%s</style>" % (html.escape(target), CSS)]
out.append("<h1>Mensajes públicos del número <span>%s</span></h1>" % html.escape(target))
out.append("<p class=warn>Estos mensajes están publicados en abierto por webs de SMS gratis: los ve cualquiera. Copia capturada el %s. Sirven para ver <b>en qué servicios se registra</b> quien use este número. Observa y anota; no los uses para entrar en ninguna cuenta.</p>" % __import__('datetime').datetime.now().strftime('%d/%m/%Y %H:%M'))

# palabras que suelen indicar un SMS de verificación
CLAVE = re.compile(r'(?i)\b(code|código|codigo|verif|otp|confirm|pin|password|contrase|login|whatsapp|telegram|google|facebook|instagram|tinder|coinbase|binance|amazon|paypal|uber|is your|es tu)\b')

report = []
for nombre, url in sitios:
    p = os.path.join(dircap, nombre + '.html')
    if not os.path.isfile(p): continue
    lines = strip_html(open(p, encoding='utf-8', errors='replace').read())
    # quedarnos con líneas que parezcan mensajes (con dígitos largos o palabras clave), sin duplicar
    msgs, seen = [], set()
    for l in lines:
        if len(l) < 6 or len(l) > 300: continue
        if (CLAVE.search(l) or re.search(r'\d{4,8}', l)) and l.lower() not in seen:
            seen.add(l.lower()); msgs.append(l)
    msgs = msgs[:40]
    out.append("<h2>%s &nbsp;<a href='%s' target='_blank' style='font-size:12px'>ver en vivo ↗</a></h2>" % (html.escape(nombre), html.escape(url, quote=True)))
    if msgs:
        for m in msgs: out.append("<div class=msg>%s</div>" % html.escape(m))
    else:
        out.append("<div class=warn>Página capturada, pero no se distinguieron mensajes automáticamente. Ábrela en vivo con el enlace de arriba.</div>")
    report.append((nombre, url, len(msgs)))
open(salida, 'w', encoding='utf-8').write('\n'.join(out))

# --- sección dentro del informe principal ---
print("<section><h2><span class='tag find'>HALLAZGO</span>⚠ Número público de SMS — DESECHABLE</h2>")
print("<p class=nota><b style='color:#ff6b6b'>Este número está listado ahora mismo en %d web(s) de SMS gratis.</b> Cualquiera puede leer sus mensajes: no es de una persona, es un número temporal. Señal fortísima de cuenta falsa o estafa. Un código verificado con este número no prueba identidad.</p>" % len(sitios))
print("<p class=nota>He guardado una <b>copia limpia de los mensajes</b> para que la leas cómodo: abre <code>mensajes-sms.html</code> en la carpeta del caso. Ahí ves en qué servicios se está registrando quien usa el número.</p>")
print("<div class=links>")
for nombre, url, n in report:
    et = "%s (%d msgs)" % (nombre, n) if n else nombre
    print("<a href='%s' target='_blank'>%s</a>" % (html.escape(url, quote=True), html.escape(et)))
print("</div></section>")
PY
    # abrir también la copia de mensajes al final
    MENSAJES_OPEN="$MENSAJES"
  else
    raw "<section><h2><span class='tag find'>Número público de SMS</h2><p class=nota>No aparece listado en las webs de SMS gratis más conocidas <b>en este momento</b>. Ojo: solo comprueba las principales y solo el estado actual — pudo usarse en el pasado. Los enlaces de «Números temporales» de abajo cubren más sitios a mano.</p></section>"
  fi

  sec "<span class='tag find'>HALLAZGO</span>ignorant — dónde está registrado este número" "$RAW/ignorant.txt" \
      "Lee así: <b>[+] = el número SÍ está registrado ahí</b> · [-] = no lo está · [x] = el sitio nos ha bloqueado por exceso de consultas, no sabemos. No se envía ningún SMS al titular, no se entera de nada."

  # phoneinfoga devuelve ~45 enlaces de búsqueda en crudo. Los convertimos
  # en botones con nombre para que se entienda qué es cada uno.
  if [ -s "$RAW/phoneinfoga.txt" ] && have python3; then
    python3 - "$RAW/phoneinfoga.txt" >> "$REPORT" <<'PY'
import sys, re, html
txt = re.sub(r'\x1b\[[0-9;]*[a-zA-Z]', '', open(sys.argv[1], encoding='utf-8', errors='replace').read())

# --- datos técnicos del número ---
campos = {'Raw local':'Número local','Local':'Formato nacional','E164':'Formato internacional',
          'International':'Sin signos','Country':'País','Carrier':'Operador'}
datos = []
for k, etq in campos.items():
    m = re.search(r'^%s:\s*(.+)$' % re.escape(k), txt, re.M)
    if m: datos.append((etq, m.group(1).strip()))
if datos:
    print("<section><h2><span class='tag find'>HALLAZGO</span>Datos técnicos del número</h2><pre>")
    for e, v in datos: print("%-22s %s" % (e + ':', html.escape(v)))
    print("</pre></section>")

# --- enlaces agrupados ---
TRAD = {
 'Social media':        ('Redes sociales', 'Busca el número escrito dentro de perfiles públicos de estas redes.'),
 'Disposable providers':('Números temporales', 'Servicios de SMS desechables. <b>Si aparece en alguno, el número no es de una persona: es una cuenta de usar y tirar.</b>'),
 'Reputation':          ('Reputación y denuncias', 'Listas donde la gente reporta números de spam, fraude o llamadas insistentes.'),
 'Individuals':         ('Directorios de personas', 'Guías telefónicas y páginas de contacto.'),
 'General':             ('Búsqueda general', 'El número suelto en Google, sin filtrar por sitio.'),
}
grupos, actual = {}, None
for linea in txt.splitlines():
    s = linea.strip()
    m = re.match(r'^([A-Za-z][A-Za-z ]+):$', s)
    if m and m.group(1) in TRAD:
        actual = m.group(1); grupos.setdefault(actual, []); continue
    if s.startswith('URL:') and actual:
        grupos[actual].append(s[4:].strip())

total = sum(len(v) for v in grupos.values())
if total:
    print("<section><h2><span class='tag srch'>BÚSQUEDA</span>%d búsquedas preparadas en Google</h2>" % total)
    print("<p class=nota>Esto <b>no son resultados</b>: son consultas ya escritas, agrupadas por objetivo. "
          "Pincha las que te interesen. Las más útiles suelen ser «Números temporales» y «Reputación».</p>")
    for clave, (titulo, expl) in TRAD.items():
        urls = grupos.get(clave) or []
        if not urls: continue
        print("<div class=grupo><h3>%s <span style='color:#5f7086;font-weight:400'>(%d)</span></h3><p>%s</p><div class=links>"
              % (html.escape(titulo), len(urls), expl))
        for u in urls:
            m = re.search(r'site%3A([A-Za-z0-9.\-]+)', u)
            etiqueta = m.group(1) if m else 'Google (sin filtro de sitio)'
            print('<a href="%s" target="_blank">%s</a>' % (html.escape(u, quote=True), html.escape(etiqueta)))
        print("</div></div>")
    print("</section>")
PY
  else
    sec "phoneinfoga — salida completa" "$RAW/phoneinfoga.txt"
  fi

  # --- plan de pivote: número -> persona ---
  local E="%2B$cc$num"
  cat >> "$REPORT" <<PIVOTE
<section><h2><span class='tag man'>MANUAL</span>Cómo llegar de este número a la persona</h2>
<p class=nota>Ninguna herramienta salta de un número a una cuenta concreta: las plataformas no publican esa relación.
Esto es lo que sí funciona, <b>en este orden</b>. Los tres primeros pasos son silenciosos — el objetivo no se entera de nada.</p>

<div class="paso"><span class="num">1</span><div>
<b>Guarda el número en la agenda de un móvil desechable.</b>
Nombre cualquiera. <b>Nunca tu teléfono personal</b>: la agenda que subas queda asociada a esa cuenta para siempre y Meta puede sugerirte a ti como contacto suyo.
</div></div>

<div class="paso"><span class="num">2</span><div>
<b>Mira qué te devuelven WhatsApp, Telegram y Signal.</b>
Suelen mostrar <b>foto de perfil y nombre</b> sin que el titular reciba nada.
Esa foto es lo más valioso de toda la investigación: guárdala.
</div></div>

<div class="paso"><span class="num">3</span><div>
<b>Pasa esa foto por búsqueda inversa.</b>
Vuelve a este programa y escribe la ruta de la imagen como objetivo: te la deja en el portapapeles y te abre Yandex, Google Lens, Bing y TinEye. Solo tienes que pulsar Ctrl+V en cada uno.
<div style="margin-top:5px;color:#8b9bb0;font-size:11.5px">Yandex es con diferencia el mejor para caras y recortes.</div>
</div></div>

<div class="paso"><span class="num">4</span><div>
<b>Sincronización de contactos en Instagram.</b>
Con una <b>cuenta desechable</b> en ese mismo móvil, activa la sincronización de contactos y mira "Descubrir personas". Si Instagram lo sugiere, ya tienes candidato.
<div style="margin-top:5px;color:#8b9bb0;font-size:11.5px">Cada vez funciona peor. Si no sugiere nada, no significa que no exista la cuenta.</div>
</div></div>

<div class="paso ruidoso"><span class="num">5</span><div>
<b>Recuperación de contraseña — el último recurso.</b>
Metiendo el número en "he olvidado mi contraseña" salen pistas parciales del email asociado (<code>j••••@gmail.com</code>).
<b style="color:#ffb454">Pero le llega un aviso al titular.</b> Si es un estafador, cambia de número y pierdes el caso. No lo hagas hasta que ya no necesites discreción.
</div></div>

<div class="paso verde"><span class="num">✔</span><div>
<b>Y ahora lo que convierte un candidato en un caso.</b>
Un perfil sugerido es una hipótesis. Se confirma cruzando cosas que el objetivo no controla:
la misma foto en otra cuenta ya vinculada al número · horas de publicación coherentes con el huso del prefijo ·
lugares, trabajo o coche que encajen con lo que ya sabías · el alias coincide con el que salió por otra vía ·
un segundo camino independiente llega al mismo perfil.
<div style="margin-top:6px"><b>Una coincidencia no es nada. Tres independientes son un caso.</b></div>
</div></div>
</section>
PIVOTE

  lnk "Truecaller"  "https://www.truecaller.com/search/es/$num"
  lnk "Sync.me"     "https://sync.me/search/?number=%2B$cc$num"
  lnk "Epieos"      "https://epieos.com/?q=%2B$cc$num"
  lnk "Google"      "https://www.google.com/search?q=%22%2B$cc$num%22+OR+%22$num%22"
  lnk "Reddit/estafas" "https://www.google.com/search?q=%22$num%22+estafa+OR+scam+OR+spam"
}

mod_domain(){
  local dom; dom=$(echo "$TARGET" | sed -E 's#^https?://##; s#^www\.##; s#/.*$##')
  run "whois"            whois $TMO_SHORT whois "$dom"
  runsh "registros DNS"  dns   $TMO_SHORT \
      "for r in A AAAA MX NS TXT SOA CNAME; do echo \"--- \$r\"; dig +short @1.1.1.1 \$r '$dom' || dig +short @8.8.8.8 \$r '$dom'; done"
  runsh "certificados (crt.sh)" crtsh 180 \
      "curl -fsSL 'https://crt.sh/?q=%25.$dom&output=json' | jq -r '.[].name_value' | tr ',' '\n' | sed 's/^\*\.//' | sort -u"
  run "subfinder · subdominios" subfinder 600 \
      subfinder -d "$dom" -all -silent -o "$RAW/subfinder_list.txt"
  runsh "URLs históricas (Wayback)" wayback 180 \
      "curl -fsSL 'http://web.archive.org/cdx/search/cdx?url=$dom/*&output=text&fl=original&collapse=urlkey&limit=400'"

  # consolidar y comprobar cuáles viven
  cat "$RAW/crtsh.txt" "$RAW/subfinder_list.txt" 2>/dev/null \
    | grep -oE '[a-zA-Z0-9._-]+\.'"${dom//./\\.}" | sort -u > "$RAW/subs_all.txt"
  local nsubs; nsubs=$(wc -l < "$RAW/subs_all.txt" 2>/dev/null || echo 0)
  echo "${D}    $nsubs subdominios únicos consolidados${N}"
  if have httpx && [ "$nsubs" -gt 0 ] && [ "$ACTIVO" = "1" ]; then
    run "httpx · cuáles responden" httpx 600 \
        httpx -l "$RAW/subs_all.txt" -silent -sc -title -tech-detect -ip -no-color
  fi

  sec "WHOIS"       "$RAW/whois.txt" "Mira la fecha de creación: un dominio de menos de 6 meses en una tienda que dice llevar 10 años es una bandera roja."
  sec "DNS"         "$RAW/dns.txt"
  sec "Subdominios consolidados ($nsubs)" "$RAW/subs_all.txt" "Unión de crt.sh y subfinder, sin duplicados."
  [ "$ACTIVO" = "1" ] && sec "Subdominios vivos (httpx)" "$RAW/httpx.txt" "Código HTTP, título, tecnología e IP de cada uno."
  sec "URLs históricas archivadas" "$RAW/wayback.txt" "Rutas que existieron alguna vez, incluidas las que ya borraron."

  lnk "crt.sh"        "https://crt.sh/?q=$dom"
  lnk "urlscan.io"    "https://urlscan.io/search/#$dom"
  lnk "VirusTotal"    "https://www.virustotal.com/gui/search/$dom"
  lnk "WHOIS histórico" "https://viewdns.info/whoisrecord/?domain=$dom"
  lnk "Reverse IP"    "https://viewdns.info/reverseip/?host=$dom&t=1"
  lnk "Netcraft"      "https://sitereport.netcraft.com/?url=$dom"
  lnk "ScamAdviser"   "https://www.scamadviser.com/check-website/$dom"
  lnk "Wayback"       "https://web.archive.org/web/*/$dom*"
  lnk "Shodan"        "https://www.shodan.io/search?query=$dom"
}

mod_ip(){
  run "whois"                 whois $TMO_SHORT whois "$TARGET"
  runsh "DNS inverso (PTR)"   ptr   $TMO_SHORT "dig +short @1.1.1.1 -x '$TARGET' || dig +short @8.8.8.8 -x '$TARGET'"
  runsh "geolocalización y ASN" geo 60 \
      "curl -fsSL 'https://ipwho.is/$TARGET' | jq '{ip,type,country,region,city,connection,timezone:.timezone.id}'"

  sec "WHOIS / asignación del rango" "$RAW/whois.txt" "El campo netname y el abuse-c te dicen a qué proveedor reclamar."
  sec "DNS inverso" "$RAW/ptr.txt"
  sec "Geolocalización y red" "$RAW/geo.txt" "Si connection.type es hosting o el ASN es de un VPS, la ubicación NO es la del usuario: es la del centro de datos."

  lnk "Shodan"     "https://www.shodan.io/host/$TARGET"
  lnk "Censys"     "https://search.censys.io/hosts/$TARGET"
  lnk "AbuseIPDB"  "https://www.abuseipdb.com/check/$TARGET"
  lnk "Spur (VPN?)" "https://spur.us/context/$TARGET"
  lnk "IPinfo"     "https://ipinfo.io/$TARGET"
  lnk "VirusTotal" "https://www.virustotal.com/gui/ip-address/$TARGET"
}

mod_wallet(){
  local chain
  case "$TARGET" in
    0x*) chain=ethereum ;;
    T*)  chain=tron ;;
    *)   chain=bitcoin ;;
  esac
  echo "${D}    cadena detectada: $chain${N}"
  runsh "saldo y actividad (Blockchair)" chain 90 \
      "curl -fsSL 'https://api.blockchair.com/$chain/dashboards/address/$TARGET' | jq '.data'"

  sec "Blockchair — estado de la dirección" "$RAW/chain.txt" \
      "Fíjate en la primera y la última transacción y en el número total: una wallet creada hace días con mucho volumen es un mulero."

  lnk "Chainabuse (¿denunciada?)" "https://www.chainabuse.com/search?query=$TARGET"
  lnk "Blockchair"  "https://blockchair.com/search?q=$TARGET"
  case "$chain" in
    ethereum) lnk "Etherscan" "https://etherscan.io/address/$TARGET" ;;
    tron)     lnk "Tronscan"  "https://tronscan.org/#/address/$TARGET" ;;
    bitcoin)  lnk "Blockchain.com" "https://www.blockchain.com/explorer/search?search=$TARGET" ;;
  esac
  lnk "Google" "https://www.google.com/search?q=%22$TARGET%22"
  lnk "Denuncias en Reddit" "https://www.google.com/search?q=%22$TARGET%22+scam+OR+estafa"
}

mod_name(){
  # Ninguna herramienta local resuelve nombres completos: aquí el valor
  # está en atacar registros y dorks, no en fuerza bruta.
  local q="${TARGET// /+}" e="%22${TARGET// /%20}%22"
  local alias1 alias2 alias3 nom ape
  nom=$(echo "$TARGET" | awk '{print tolower($1)}')
  ape=$(echo "$TARGET" | awk '{print tolower($2)}')
  alias1="$nom$ape"; alias2="$nom.$ape"; alias3="${nom:0:1}$ape"

  { echo "Alias probables derivados del nombre:"
    echo "  $alias1"; echo "  $alias2"; echo "  $alias3"
    echo; echo "Pasa cada uno por el modo «nombre de usuario» de este programa."
    echo; echo "Dorks listos para copiar:"
    echo "  \"$TARGET\" site:linkedin.com/in"
    echo "  \"$TARGET\" (filetype:pdf | filetype:docx | filetype:xlsx)"
    echo "  \"$TARGET\" (\"administrador\" | \"CEO\" | \"socio\" | \"director\")"
    echo "  \"$TARGET\" (site:opencorporates.com | site:libreborme.net)"
    echo "  \"$TARGET\" (estafa | fraude | denuncia | scam)"
  } > "$RAW/pistas.txt"
  printf "  ${G}✔${N} %-32s ${D}alias y dorks generados${N}\n" "derivación de alias"

  sec "Por dónde seguir" "$RAW/pistas.txt" \
      "Un nombre completo no se resuelve con herramientas automáticas: se resuelve por registros (mercantil, sanciones, juzgados) y por los alias que esa persona usa online."

  lnk "OpenCorporates"    "https://opencorporates.com/companies?q=$q"
  lnk "OpenSanctions"     "https://www.opensanctions.org/search/?q=$q"
  lnk "Aleph (OCCRP)"     "https://aleph.occrp.org/search?q=$q"
  lnk "ICIJ Offshore"     "https://offshoreleaks.icij.org/search?q=$q"
  lnk "Libre BORME"       "https://libreborme.net/borme/busqueda/?q=$q"
  lnk "UK Companies House" "https://find-and-update.company-information.service.gov.uk/search?q=$q"
  lnk "LittleSis"         "https://littlesis.org/search?q=$q"
  lnk "CourtListener"     "https://www.courtlistener.com/?q=$q"
  lnk "Google exacto"     "https://www.google.com/search?q=$e"
  lnk "LinkedIn (dork)"   "https://www.google.com/search?q=$e+site:linkedin.com/in"
}

mod_file(){
  run "exiftool · metadatos" exif $TMO_SHORT exiftool -a -G1 -s "$TARGET"
  sec "<span class='tag find'>HALLAZGO</span>Metadatos del archivo" "$RAW/exif.txt" \
      "Lo que importa: <b>GPSPosition</b> (dónde se hizo), <b>Model</b> (con qué cámara o móvil), <b>CreateDate</b> (cuándo de verdad) y <b>Author</b>. Instagram, WhatsApp y Facebook borran todo esto: si la foto conserva EXIF, <b>no salió de una red social</b> — te la pasaron directa o la sacaste de una web."

  # --- coordenadas ---
  if grep -qi "GPS Position\|GPSLatitude" "$RAW/exif.txt" 2>/dev/null; then
    local coord; coord=$(exiftool -c "%.6f" -GPSPosition -s3 "$TARGET" 2>/dev/null | head -1 | tr -d ' ')
    if [ -n "$coord" ]; then
      lnk "📍 Coordenadas en el mapa" "https://www.google.com/maps?q=$coord"
      echo "  ${G}${B}★ La foto lleva coordenadas GPS: $coord${N}"
    fi
  fi

  # --- copia de trabajo, sin metadatos, para poder compartirla sin filtrar nada ---
  local limpia="$CASE/copia-sin-metadatos.${TARGET##*.}"
  if cp "$TARGET" "$limpia" 2>/dev/null && exiftool -all= -overwrite_original "$limpia" >/dev/null 2>&1; then
    printf "  ${G}✔${N} %-32s ${D}copia-sin-metadatos${N}\n" "copia limpia para compartir"
  fi

  # --- portapapeles + apertura de los buscadores ---
  local pegado=0
  if copiar_imagen "$TARGET"; then
    pegado=1
    echo "  ${G}${B}✔ Imagen copiada al portapapeles.${N} ${D}Pulsa Ctrl+V en cada pestaña.${N}"
  fi
  echo "  ${Y}▸${N} abriendo los 4 buscadores en el navegador aislado..."
  abrir_seguro "https://yandex.com/images/" \
               "https://lens.google.com/" \
               "https://www.bing.com/visualsearch" \
               "https://tineye.com/"

  cat >> "$REPORT" <<FOTO
<section><h2><span class='tag man'>MANUAL</span>Búsqueda inversa — 4 pestañas ya abiertas</h2>
<p class=nota>$( [ "$pegado" = 1 ] && echo "La imagen <b>ya está en tu portapapeles</b>: en cada pestaña pulsa <code>Ctrl+V</code> y busca." \
   || echo "Arrastra la foto a cada buscador, o pulsa su botón de subir imagen." )
Se han abierto en el <b>navegador aislado</b>, no en el tuyo personal.</p>
<div class="paso"><span class="num">1</span><div><b>Yandex</b> — el mejor con diferencia para caras, recortes y fotos reutilizadas. Empieza siempre por aquí.</div></div>
<div class="paso"><span class="num">2</span><div><b>Google Lens</b> — el mejor para objetos, ropa, logos y lugares del fondo.</div></div>
<div class="paso"><span class="num">3</span><div><b>Bing Visual</b> — tercera opinión, va bien con edificios.</div></div>
<div class="paso"><span class="num">4</span><div><b>TinEye</b> — ordena por fecha: te dice <b>dónde apareció esa foto por primera vez</b>. Si la aparición más antigua es un banco de imágenes o el perfil de otra persona, la cuenta es falsa y ya lo sabes.</div></div>
<div class="paso verde"><span class="num">✔</span><div>Si la foto sale en un banco de imágenes, en un perfil con otro nombre, o en cero sitios pero con EXIF intacto — cada caso te dice algo distinto sobre quién hay detrás.</div></div>
</section>
FOTO

  lnk "FotoForensics (¿retocada?)" "https://fotoforensics.com/"
  lnk "Forensically"   "https://29a.ch/photo-forensics/"
}

# ==========================================================
#  FLUJO PRINCIPAL
# ==========================================================
comprobar(){
  local falta=0
  for t in maigret holehe curl jq; do have "$t" || falta=1; done
  if [ "$falta" = 1 ]; then
    echo "${Y}  Faltan herramientas básicas.${N}"
    echo "  Cierra esto y ejecuta primero ${B}1-INSTALAR.bat${N}"
    echo; read -rp "  Enter para continuar igualmente..." _
  fi

  banner
  echo "${B}  Comprobación de seguridad${N}"
  echo
  SALIDA_OK=1; SALIDA_TXT=""
  chequeo_salida
  echo
  if [ -n "$NAV" ]; then
    echo "  ${G}⛊ Navegador aislado listo${N} ${D}($(basename "$NAV"))${N}"
    echo "  ${D}  Todo lo que abra este programa va a un perfil aparte,${N}"
    echo "  ${D}  sin tus cookies ni tus sesiones. Tu Instagram, tu Google${N}"
    echo "  ${D}  y tu correo no se enteran de lo que investigas.${N}"
  else
    echo "  ${Y}⚠ No encuentro Chrome ni Edge.${N}"
    echo "  ${D}  Los enlaces se abrirán en tu navegador normal, con tus${N}"
    echo "  ${D}  sesiones abiertas. Cuidado con visitar perfiles logueado.${N}"
  fi
  echo
  if [ "${SALIDA_OK:-0}" = "0" ]; then
    echo "  ${Y}${B}Recomendación:${N} ${D}enciende una VPN antes de seguir.${N}"
    echo "  ${D}Consultar crt.sh o Google no te expone. Pero abrir la web del${N}"
    echo "  ${D}objetivo, su perfil o un enlace que él controle, sí: le llega${N}"
    echo "  ${D}tu IP, tu proveedor y tu ciudad aproximada.${N}"
    echo
  fi
  read -rp "  Enter para empezar..." _
}

investigar(){
  banner
  echo "${D} Pega lo que quieras investigar. Detecto solo qué es.${N}"
  echo "${D} Vale: email · usuario · dominio · IP · teléfono · wallet · ruta de foto${N}"
  echo
  echo "${D} Atajo: escribe  vpn  para comprobar tu conexión sin investigar nada.${N}"
  echo
  read -rp "${B}  ▶ Objetivo: ${N}" TARGET
  TARGET=$(echo "$TARGET" | xargs)   # trim
  [ -z "$TARGET" ] && return 1

  # --- atajo: comprobación de conexión ---
  if [ "${TARGET,,}" = "vpn" ]; then
    echo; hr; echo "${B}  Estado de tu conexión${N}"; echo
    chequeo_salida
    echo
    local v6; v6=$(curl -fsSL -m 8 https://api6.ipify.org 2>/dev/null)
    if [ -n "$v6" ]; then
      echo "  ${Y}⚠ IPv6 activa y visible: $v6${N}"
      echo "  ${D}  Si tu VPN no cubre IPv6, una web puede verte por ahí${N}"
      echo "  ${D}  aunque la IPv4 esté tapada. Mullvad y Proton lo cubren.${N}"
    else
      echo "  ${G}⛊ Sin IPv6 expuesta.${N}"
    fi
    echo
    echo "  ${D}Prueba oficial de Mullvad (detecta fugas de DNS y WebRTC):${N}"
    echo "  ${C}https://mullvad.net/check${N}"
    read -rp "  ¿Abrirla en el navegador aislado? [Enter=sí / n=no] " ab
    [ "${ab,,}" != "n" ] && abrir_seguro "https://mullvad.net/check"
    hr
    return 1
  fi

  TIPO=$(detect "$TARGET")
  echo
  echo "  Detectado como ${G}${B}$(nombre_tipo "$TIPO")${N}"
  read -rp "  ¿Correcto? [Enter=sí / c=cambiar] " r
  if [ "${r,,}" = "c" ]; then
    echo "   1 email   2 usuario   3 dominio   4 IP   5 teléfono"
    echo "   6 wallet  7 archivo  8 nombre de persona/empresa"
    read -rp "   Elige: " o
    case "$o" in 1)TIPO=email;;2)TIPO=username;;3)TIPO=domain;;4)TIPO=ip;;
                 5)TIPO=phone;;6)TIPO=wallet;;7)TIPO=file;;8)TIPO=name;;esac
  fi

  echo
  echo "  ${D}¿Por qué investigas esto? Queda escrito en el informe.${N}"
  echo "  ${D}No es burocracia: si el caso acaba en una denuncia, esa línea${N}"
  echo "  ${D}es lo que demuestra que tenías un motivo y no ibas de pesca.${N}"
  read -rp "  ▶ Motivo: " MOTIVO
  [ -z "$MOTIVO" ] && MOTIVO="no indicado"

  MAIGRET_SEL="--top-sites 500"; ACTIVO=0; CC_DEFAULT=34
  if [ "$TIPO" = "username" ] || [ "$TIPO" = "email" ]; then
    read -rp "  Profundidad [Enter=rápida ~500 sitios / p=profunda TODA la base, tarda mucho] " p
    [ "${p,,}" = "p" ] && MAIGRET_SEL="-a"
  fi
  if [ "$TIPO" = "domain" ]; then
    echo "  ${D}Sondeo activo = conectar a cada subdominio para ver si responde.${N}"
    echo "  ${D}Es tráfico HTTP normal, pero solo hazlo si tienes autorización.${N}"
    read -rp "  ¿Sondeo activo con httpx? [Enter=no / s=sí] " a
    [ "${a,,}" = "s" ] && ACTIVO=1
  fi
  if [ "$TIPO" = "phone" ] && [[ "$TARGET" != +* ]]; then
    read -rp "  Prefijo de país sin el + [Enter=34 España] " c
    [ -n "$c" ] && CC_DEFAULT="$c"
  fi

  local slug ts
  slug=$(echo "$TARGET" | tr -c 'a-zA-Z0-9._@-' '_' | cut -c1-50)
  ts=$(date +%Y%m%d-%H%M%S)
  CASE="$CASES/${slug}_${ts}"; RAW="$CASE/raw"
  mkdir -p "$RAW"
  REPORT="$CASE/informe.html"
  LINKS=""
  MENSAJES_OPEN=""
  informe_inicio

  echo; hr
  echo "${B}  Investigando ${C}$TARGET${N}"
  echo "${D}  Ctrl+C para abortar. Los módulos lentos tienen tope de tiempo.${N}"
  hr
  local t0=$SECONDS
  case "$TIPO" in
    email)    mod_email    ;;
    username) mod_username ;;
    phone)    mod_phone    ;;
    domain)   mod_domain   ;;
    ip)       mod_ip       ;;
    wallet)   mod_wallet   ;;
    file)     mod_file     ;;
    name)     mod_name     ;;
  esac
  informe_fin

  # --- mapa de conexiones (estilo Maltego), automático ---
  MAPA=""
  if have python3 && [ -f "$BASE_DIR/agente/mapa.py" ]; then
    MAPA=$(python3 "$BASE_DIR/agente/mapa.py" "$CASE" 2>/dev/null | head -1)
  fi

  hr
  echo "${G}${B}  Listo en $((SECONDS-t0))s${N}"
  echo "  Informe: ${C}$REPORT${N}"
  [ -n "$MAPA" ] && echo "  Mapa:    ${C}$MAPA${N}"
  [ -n "$MENSAJES_OPEN" ] && echo "  ${R}Mensajes SMS capturados: ${C}$MENSAJES_OPEN${N}"
  echo "  Datos crudos: ${D}$RAW${N}"
  echo

  if have explorer.exe; then
    explorer.exe "$(wslpath -w "$REPORT" 2>/dev/null)" 2>/dev/null &
    [ -n "$MAPA" ] && { sleep 1; explorer.exe "$(wslpath -w "$MAPA" 2>/dev/null)" 2>/dev/null & }
    [ -n "$MENSAJES_OPEN" ] && { sleep 1; explorer.exe "$(wslpath -w "$MENSAJES_OPEN" 2>/dev/null)" 2>/dev/null & }
    echo "${D}  Abriendo informe y mapa en tu navegador de Windows...${N}"
  elif have xdg-open; then xdg-open "$REPORT" >/dev/null 2>&1 &
  else echo "${D}  Ábrelo a mano desde la carpeta casos\\.${N}"; fi
  return 0
}

# ---------- bucle ----------
comprobar
while true; do
  investigar || true
  echo
  read -rp "  ${B}¿Otra investigación? [Enter=sí / q=salir] ${N}" again
  [ "${again,,}" = "q" ] && break
done
echo; echo "${D}  Hasta luego.${N}"; echo
