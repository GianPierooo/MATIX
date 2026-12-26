"""Arma la página para escuchar las muestras: un solo HTML autocontenido
(los audios van dentro en base64), sin internet. Uso, después de
sintetizar.py:

    python tools/sonido/pagina.py   # -> tools/sonido/salida/escuchar.html
"""

from __future__ import annotations

import base64
import html
import json
from pathlib import Path

SALIDA = Path(__file__).resolve().parent / "salida"


def b64(ruta: Path) -> str:
    return base64.b64encode(ruta.read_bytes()).decode("ascii")


def main() -> None:
    m = json.loads((SALIDA / "medidas.json").read_text(encoding="utf-8"))
    audios: dict[str, str] = {}

    def registrar(rel: str, tipo: str) -> str:
        clave = f"a{len(audios)}"
        audios[clave] = f"data:{tipo};base64,{b64(SALIDA / rel)}"
        return clave

    estilos_html = []
    for nombre, est in m["efectos"].items():
        filas = []
        for clave, s in est["sonidos"].items():
            botones = []
            for i, v in enumerate(s["variantes"]):
                id_ = registrar(v["archivo"], "audio/wav")
                etiqueta = "Escuchar" if len(s["variantes"]) == 1 else f"Variante {i + 1}"
                botones.append(
                    f'<button class="tocar" data-a="{id_}" '
                    f'data-estilo="{nombre}">{etiqueta}</button>'
                )
            v0 = s["variantes"][0]
            medida = (
                f'{v0["ms_cuerpo"]} ms que se oyen · {v0["lufs"]} LUFS · '
                f'pico {v0["pico_dbtp"]} dBTP'
            )
            filas.append(
                f'<div class="sonido {s["grupo"]}">'
                f'<div><div class="nombre">{html.escape(s["titulo"])}'
                f'{" <span class=chip>especial</span>" if s["grupo"] == "especial" else ""}'
                f'</div><div class="momento">{html.escape(s["momento"])}</div>'
                f'<div class="medida">{medida}</div></div>'
                f'<div class="botones">{"".join(botones)}</div></div>'
            )
        estilos_html.append(
            f'<section class="estilo" id="{nombre}"><div class="cab">'
            f'<div><h2>Estilo {html.escape(est["titulo"])}</h2>'
            f'<p>{html.escape(est["descripcion"])}</p></div>'
            f'<button class="todos" data-estilo="{nombre}">Escuchar la familia</button>'
            f'</div>{"".join(filas)}</section>'
        )

    amb_html = []
    for clave, a in m["ambientes"].items():
        rel = a["archivo_ogg"] or a["archivo_wav"]
        tipo = "audio/ogg" if a["archivo_ogg"] else "audio/wav"
        id_ = registrar(rel, tipo)
        u = a["union"]
        amb_html.append(
            f'<div class="sonido amb"><div><div class="nombre">'
            f'{html.escape(a["titulo"])}</div>'
            f'<div class="momento">{html.escape(a["momento"])}</div>'
            f'<div class="medida">bucle de {a["segundos"]:.0f} s · {a["lufs"]} LUFS'
            f' · pico {a["pico_dbtp"]} dBTP · {a["kb_ogg"]} KB · unión: '
            f'salto {u["salto_vs_p99"]}x, cambio de sonido {u["flujo_union_vs_p95"]}x'
            f' (1 o menos = no se nota en números)</div></div>'
            f'<div class="botones"><button class="bucle" data-a="{id_}">Reproducir</button>'
            f'<button class="union" data-a="{id_}">Oír la unión</button></div></div>'
        )

    pagina = PLANTILLA.replace("{{ESTILOS}}", "".join(estilos_html)).replace(
        "{{AMBIENTES}}", "".join(amb_html)
    ).replace("{{AUDIOS}}", json.dumps(audios))
    destino = SALIDA / "escuchar.html"
    destino.write_text(pagina, encoding="utf-8")
    print(destino, f"{destino.stat().st_size / 1024 / 1024:.1f} MB")


PLANTILLA = """<!DOCTYPE html>
<html lang="es"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Sonidos de Matix: muestras</title>
<style>
:root{--bg:#F6F5FB;--card:#fff;--text:#16142A;--muted:#5D5A73;--accent:#6B4FD8;
--suave:#EEEAFD;--linea:#E4E1F0}
@media (prefers-color-scheme:dark){:root{--bg:#0E0D18;--card:#1A1828;--text:#F1EFFA;
--muted:#A9A5BF;--accent:#A893FF;--suave:#272241;--linea:#2C2940}}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--text);
font:15px/1.45 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif}
main{max-width:880px;margin:0 auto;padding:28px 18px 60px}
h1{font-size:26px;margin:0 0 6px;letter-spacing:-.3px}
h2{font-size:19px;margin:0 0 4px}
p{margin:0;color:var(--muted)}
.intro{margin-bottom:22px}
.vol{display:flex;align-items:center;gap:10px;margin:14px 0 26px;color:var(--muted)}
.vol input{accent-color:var(--accent);width:180px}
.estilo,.ambientes{background:var(--card);border-radius:18px;padding:18px;margin-bottom:18px;
box-shadow:0 1px 3px rgba(20,10,60,.06)}
.cab{display:flex;justify-content:space-between;gap:12px;align-items:flex-start;margin-bottom:10px}
.sonido{display:flex;justify-content:space-between;gap:14px;align-items:center;
padding:12px 0;border-top:1px solid var(--linea)}
.nombre{font-weight:650}
.momento{color:var(--muted);font-size:14px}
.medida{color:var(--muted);font-size:12px;margin-top:2px;font-variant-numeric:tabular-nums}
.chip{font-size:11px;font-weight:600;background:var(--suave);color:var(--accent);
border-radius:999px;padding:2px 8px;margin-left:6px;vertical-align:2px}
.botones{display:flex;gap:6px;flex-wrap:wrap;justify-content:flex-end}
button{font:inherit;font-size:14px;border:1px solid var(--linea);background:var(--suave);
color:var(--text);border-radius:999px;padding:7px 14px;cursor:pointer;white-space:nowrap}
button:hover{border-color:var(--accent)}
button.on{background:var(--accent);color:#fff;border-color:var(--accent)}
.todos{background:var(--accent);color:#fff;border-color:var(--accent)}
.nota{font-size:13px;color:var(--muted);margin-top:22px}
@media (max-width:560px){.sonido{flex-direction:column;align-items:flex-start}
.botones{justify-content:flex-start}.cab{flex-direction:column}}
</style></head><body><main>
<div class="intro"><h1>Sonidos de Matix</h1>
<p>Dos estilos de la misma familia (Re mayor, el mismo timbre en cada estilo) y tres
ambientes. Escúchalos con el volumen del celular a la mitad, que es como se van a oír.
Elige un estilo de efectos y dime qué ambientes se quedan.</p></div>
<label class="vol">Volumen <input id="vol" type="range" min="0" max="1" step="0.01" value="0.8"></label>
{{ESTILOS}}
<section class="ambientes"><div class="cab"><div><h2>Ambientes</h2>
<p>Solo suenan si tú los pones (nunca al abrir la app). Entran despacio y se apagan
despacio. "Oír la unión" empieza 5 s antes del final para que escuches el empalme.</p>
</div></div>{{AMBIENTES}}</section>
<p class="nota">Todo hecho por síntesis propia con tools/sonido/sintetizar.py: sin
bancos de sonido, sin IA y sin licencias ajenas.</p>
</main>
<script>
const AUDIOS = {{AUDIOS}};
let ctx, maestro;
const buffers = {};
function audio(){
  if(!ctx){ctx=new (window.AudioContext||window.webkitAudioContext)();
    maestro=ctx.createGain();maestro.gain.value=+document.getElementById('vol').value;
    maestro.connect(ctx.destination);}
  if(ctx.state==='suspended')ctx.resume();
  return ctx;
}
document.getElementById('vol').addEventListener('input',e=>{if(maestro)maestro.gain.value=+e.target.value});
async function buffer(id){
  if(buffers[id])return buffers[id];
  const datos=AUDIOS[id];const bin=atob(datos.split(',')[1]);
  const bytes=new Uint8Array(bin.length);for(let i=0;i<bin.length;i++)bytes[i]=bin.charCodeAt(i);
  try{buffers[id]=await audio().decodeAudioData(bytes.buffer);}
  catch(e){alert('Este navegador no pudo abrir el audio (prueba con Chrome o Edge).');throw e;}
  return buffers[id];
}
async function tocar(id,cuando=0){
  const b=await buffer(id);const s=audio().createBufferSource();
  s.buffer=b;s.connect(maestro);s.start(audio().currentTime+cuando);return s;
}
document.querySelectorAll('button.tocar').forEach(b=>b.addEventListener('click',()=>tocar(b.dataset.a)));
document.querySelectorAll('button.todos').forEach(b=>b.addEventListener('click',async()=>{
  const ids=[...document.querySelectorAll(`#${b.dataset.estilo} .sonido`)]
    .map(f=>f.querySelector('button.tocar').dataset.a);
  for(const id of ids)await buffer(id);
  let t=0;for(const id of ids){tocar(id,t);t+=buffers[id].duration+0.45;}
}));
let sonando=null;
function parar(){
  if(!sonando)return;const {s,g,boton}=sonando;const ahora=audio().currentTime;
  g.gain.cancelScheduledValues(ahora);g.gain.setValueAtTime(g.gain.value,ahora);
  g.gain.linearRampToValueAtTime(0,ahora+2);s.stop(ahora+2.05);
  boton.classList.remove('on');boton.textContent=boton.dataset.t;sonando=null;
}
async function bucle(boton,desde){
  const misma=sonando&&sonando.boton===boton;parar();if(misma)return;
  const b=await buffer(boton.dataset.a);const c=audio();
  const s=c.createBufferSource();s.buffer=b;s.loop=true;
  const g=c.createGain();g.gain.value=0;s.connect(g);g.connect(maestro);
  s.start(c.currentTime,desde?Math.max(0,b.duration-5):0);
  g.gain.linearRampToValueAtTime(1,c.currentTime+(desde?0.3:1.5));
  boton.dataset.t=boton.dataset.t||boton.textContent;boton.textContent='Detener';
  boton.classList.add('on');sonando={s,g,boton};
}
document.querySelectorAll('button.bucle').forEach(b=>b.addEventListener('click',()=>bucle(b,false)));
document.querySelectorAll('button.union').forEach(b=>b.addEventListener('click',()=>bucle(b,true)));
</script></body></html>"""

if __name__ == "__main__":
    main()
