# 🛡️ CENTINELA

**Una suite de OSINT para Windows, pensada para novatos. Investiga estafas de forma guiada, segura y del lado bueno de la ley.**

CENTINELA junta las mejores herramientas OSINT libres en una interfaz de doble clic, sin necesidad de saber programar. Instala todo lo que hace falta, te protege mientras investigas, y te enseña la metodología profesional por el camino.

> ⚠️ **Uso responsable.** CENTINELA solo consulta fuentes públicas (recolección pasiva). Está pensado para verificar estafas, empresas y dominios, y para protegerte. Investigar a un particular que no comete ningún delito puede ser acoso o descubrimiento de secretos (art. 197 CP en España) aunque cada dato fuera público. **Observa, documenta y entrega a las autoridades. No actúes por tu cuenta.**

---

## ✨ Qué hace

- **Investigador automático** — le das un email, usuario, dominio, IP, teléfono, wallet o foto, y lanza las herramientas que correspondan, generando un informe HTML claro.
- **Panel de 150+ herramientas** — un dashboard web que abre cada herramienta con tu búsqueda ya insertada, organizado por categorías.
- **Mapa de conexiones** — dibuja el grafo de relaciones de un caso, al estilo Maltego, automáticamente.
- **Analista con IA local** — un modelo que corre en tu ordenador (vía Ollama), lee tus casos y te aconseja el siguiente paso, sin que nada salga de tu equipo.
- **Rastreo automático** — la IA decide sola el siguiente paso y encadena la investigación (solo herramientas pasivas y controladas).
- **Protección integrada** — navegador aislado, comprobación de VPN, y detección de números de SMS desechables.

## 🧩 Herramientas que integra

theHarvester · Subfinder · httpx · Maigret · Sherlock · Holehe · Ignorant · PhoneInfoga · SpiderFoot · Ollama · exiftool · y decenas de servicios web.

---

## 🚀 Instalación (Windows)

CENTINELA usa **WSL** (Linux dentro de Windows) por debajo. No necesitas saber usarlo: los `.bat` lo montan solos.

1. Descarga o clona este repositorio en una carpeta simple, por ejemplo `C:\CENTINELA` (evita OneDrive).
2. Doble clic en **`1-INSTALAR.bat`** — instala WSL/Ubuntu y todas las herramientas. Sigue lo que te diga en pantalla.
3. (Opcional) **`INSTALAR-AGENTE.bat`** para el analista con IA local, y **`INSTALAR-SPIDERFOOT.bat`** para SpiderFoot.
4. ¡Listo! Usa **`2-INVESTIGAR.bat`** para empezar.

### Los botones

| Archivo | Para qué |
|---|---|
| `1-INSTALAR.bat` | Instalación (una vez) |
| `2-INVESTIGAR.bat` | Investigar un objetivo |
| `3-NAVEGADOR-SEGURO.bat` | Abrir el panel en un navegador aislado |
| `4-RED-Y-VPN.bat` | Arreglar la red de WSL con la VPN |
| `ARREGLAR-DNS.bat` | Arreglar el DNS si algo no conecta |
| `5-ANALIZAR.bat` | El analista con IA lee un caso |
| `RASTREO.bat` | Rastreo automático dirigido por IA |
| `MAPA.bat` | Mapa de conexiones de un caso |
| `CLAVES.bat` | Configurar tus claves API |
| `INSTALAR-AGENTE.bat` | Instalar el analista local (Ollama) |
| `INSTALAR-SPIDERFOOT.bat` | Instalar SpiderFoot |
| `SPIDERFOOT.bat` | Abrir SpiderFoot |

---

## 🔑 Claves API (opcional pero recomendado)

Muchas herramientas rinden mucho más con claves API gratuitas. Copia `claves/CLAVES-EJEMPLO.txt` a `claves/CLAVES.txt`, pega tus claves, y ejecuta `CLAVES.bat`.

**Nunca subas tu `CLAVES.txt` a ningún sitio.** El `.gitignore` ya lo evita.

---

## 🔒 Privacidad y seguridad

- Todo corre **en tu ordenador**. El analista de IA es local (offline).
- El navegador aislado no toca tus sesiones personales.
- CENTINELA comprueba si sales por VPN antes de investigar.
- Solo recolección **pasiva**: no ataca ni toca los servidores del objetivo.

---

## ⚖️ Aviso legal

Este software se ofrece "tal cual", sin garantías (ver `LICENSE`). El autor no se responsabiliza del mal uso. Consultar fuentes públicas es legal; lo que hagas con la información, no necesariamente. Para casos reales, **documenta y denuncia a las autoridades** (Policía, Guardia Civil, INCIBE 017 en España; IC3 en EE.UU.). No soy abogado: para lo serio, consulta con uno.

---

## 🤝 Contribuir

¿Ideas, módulos nuevos, correcciones? Los *issues* y *pull requests* son bienvenidos. La meta es que un novato pueda investigar una estafa de forma segura y aprender por el camino.

Hecho con la ayuda de la comunidad OSINT. Del lado bueno, siempre.
