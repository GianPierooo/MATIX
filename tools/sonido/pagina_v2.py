"""Página para escuchar los sonidos de Matix (vuelta 2), en un solo archivo
y sin internet: salida/escuchar_v2.html.

- Efectos en el estilo Mixto (el que trae la app por defecto), y también en
  Cálido y Cristal para comparar.
- Ambientes: el "antes" (v1, un archivo de 30 s en bucle) y el "después"
  (v2). El después corre en el navegador el MISMO programador que la app:
  cada capa arranca en un punto al azar, se funde 1.5 s con la vuelta
  anterior y su volumen se mueve despacio. Tiene temporizador con bajada
  suave.
Usa los mismos archivos que van en la app (app/assets/sonido).
"""

from __future__ import annotations

import base64
import json
import sys
from pathlib import Path

RAIZ = Path(__file__).resolve().parent
ASSETS = RAIZ.parent.parent / "app" / "assets" / "sonido"
SALIDA = RAIZ / "salida"

EFECTOS = [
    ("aparicion", "Aparece Matix", 1), ("guardado", "Guardado", 3),
    ("completado", "Tarea completada", 3), ("meta", "Meta cumplida", 1),
    ("error", "Algo no salió", 1), ("borrar", "Borrado", 1),
    ("dictado_inicio", "Empiezas a dictar", 1), ("dictado_fin", "Terminas de dictar", 1),
    ("conteo", "Cuenta del entreno", 1), ("fin_descanso", "Fin del descanso", 1),
]
AMBIENTES = [
    ("lluvia", "Lluvia", [("cortina", 19), ("gotas", 31), ("fondo", 43)], "lluvia"),
    ("mar", "Mar", [("olas", 37), ("resaca", 23), ("fondo", 41)], "mar"),
    ("marron", "Ruido marrón", [("base", 23), ("hondo", 17)], None),
    ("noche", "Noche tranquila", [("grillos", 29), ("coro", 37), ("viento", 47)], None),
    ("concentracion", "Concentración", [("a", 19), ("b", 23), ("c", 29)], None),
    ("fondo", "Fondo suave", [("pad", 30), ("voces", 41), ("aire", 17)], "pad"),
]


def b64(ruta: Path) -> str:
    return base64.b64encode(ruta.read_bytes()).decode()


def carpeta(estilo: str, clave: str) -> str:
    if estilo == "mixto":
        return "mixto" if clave in ("aparicion", "meta") else "calido"
    return estilo


def main() -> int:
    datos: dict = {"efectos": {}, "ambientes": []}
    for estilo in ("mixto", "calido", "cristal"):
        lista = []
        for clave, titulo, variantes in EFECTOS:
            archivos = []
            for v in range(variantes):
                nombre = f"{clave}.wav" if variantes == 1 else f"{clave}_{v + 1}.wav"
                archivos.append("data:audio/wav;base64," + b64(ASSETS / carpeta(estilo, clave) / nombre))
            lista.append({"clave": clave, "titulo": titulo, "archivos": archivos})
        datos["efectos"][estilo] = lista
    for clave, titulo, capas, viejo in AMBIENTES:
        amb = {"clave": clave, "titulo": titulo, "capas": [], "antes": None}
        for c, seg in capas:
            amb["capas"].append({"seg": seg, "src": "data:audio/mp4;base64,"
                                 + b64(ASSETS / "ambientes" / f"{clave}_{c}.m4a")})
        if viejo:
            ogg = SALIDA / "ambientes" / f"{viejo}.ogg"
            if ogg.exists():
                amb["antes"] = "data:audio/ogg;base64," + b64(ogg)
        datos["ambientes"].append(amb)

    html = PLANTILLA.replace("__DATOS__", json.dumps(datos))
    destino = SALIDA / "escuchar_v2.html"
    destino.write_text(html, encoding="utf-8")
    print(destino, round(destino.stat().st_size / 1024 / 1024, 2), "MB")
    return 0


PLANTILLA = r"""<!DOCTYPE html>
<html lang="es"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Sonidos de Matix</title>
<style>
:root{--f:#0f1115;--t:#eef0f4;--m:#9aa3b2;--a:#7c9cff;--c:#1a1d24;--l:#2a2f3a}
*{box-sizing:border-box}body{margin:0;background:var(--f);color:var(--t);font:15px/1.45 system-ui,-apple-system,Segoe UI,Roboto,sans-serif}
main{max-width:720px;margin:0 auto;padding:24px 16px 64px}
h1{font-size:24px;margin:0 0 4px}h2{font-size:18px;margin:32px 0 8px}
p{color:var(--m);margin:4px 0 12px}
.tarjeta{background:var(--c);border:1px solid var(--l);border-radius:14px;padding:14px;margin:10px 0}
.fila{display:flex;align-items:center;gap:10px;flex-wrap:wrap}
.fila>span{flex:1;min-width:140px}
button{background:var(--l);color:var(--t);border:0;border-radius:10px;padding:10px 14px;font:inherit;cursor:pointer}
button.on{background:var(--a);color:#0b0d12}
.pequeno{color:var(--m);font-size:13px}
input[type=range]{width:100%}
</style></head><body><main>
<h1>Sonidos de Matix</h1>
<p>Todo es síntesis propia. Usa audífonos o un parlante para escuchar bien. El volumen general de abajo afecta a todo.</p>
<div class="tarjeta"><div class="pequeno">Volumen</div><input id="vol" type="range" min="0" max="1" step="0.01" value="0.7"></div>

<h2>Efectos</h2>
<p>Mixto es el que trae la app: Cálido para el día a día y Cristal para "aparece Matix" y la meta cumplida.</p>
<div class="fila" id="estilos"></div>
<div id="efectos"></div>
<div class="tarjeta"><div class="fila"><span>Toda la familia, uno tras otro</span><button id="familia">Escuchar</button></div></div>

<h2>Ambientes</h2>
<p>"Antes" es la versión anterior: un archivo de 30 s que se repetía igual. "Después" es la nueva: capas de largos distintos que arrancan en puntos al azar. Es lo mismo que hace la app, así que nunca suena igual dos veces.</p>
<div class="tarjeta"><div class="pequeno">Temporizador del "después" (con bajada suave al final)</div>
<div class="fila" id="temps"></div></div>
<div id="ambientes"></div>
</main>
<script>
const D = __DATOS__;
const ctx = new (window.AudioContext||window.webkitAudioContext)();
const general = ctx.createGain(); general.connect(ctx.destination);
const vol = document.getElementById('vol');
general.gain.value = +vol.value; vol.oninput = () => general.gain.value = +vol.value;
const cache = new Map();
async function buf(src){ if(!cache.has(src)) cache.set(src, fetch(src).then(r=>r.arrayBuffer()).then(b=>ctx.decodeAudioData(b))); return cache.get(src); }
function sonar(b, g=0.6, t=ctx.currentTime){ const s=ctx.createBufferSource(); s.buffer=b; const v=ctx.createGain(); v.gain.value=g; s.connect(v).connect(general); s.start(t); return s; }

// ---------------- efectos
let estilo='mixto'; const turno={};
const est=document.getElementById('estilos');
for(const [k,t] of [['mixto','Mixto'],['calido','Cálido'],['cristal','Cristal']]){
  const b=document.createElement('button'); b.textContent=t; b.dataset.k=k; if(k===estilo) b.className='on';
  b.onclick=()=>{estilo=k; [...est.children].forEach(x=>x.className=x.dataset.k===k?'on':''); pintar();}; est.appendChild(b);
}
function pintar(){
  const c=document.getElementById('efectos'); c.innerHTML='';
  for(const e of D.efectos[estilo]){
    const d=document.createElement('div'); d.className='tarjeta';
    d.innerHTML=`<div class="fila"><span>${e.titulo}${e.archivos.length>1?` <span class="pequeno">(${e.archivos.length} variantes que se turnan)</span>`:''}</span><button>Escuchar</button></div>`;
    d.querySelector('button').onclick=async()=>{ await ctx.resume(); const i=(turno[e.clave]=((turno[e.clave]??-1)+1)%e.archivos.length); sonar(await buf(e.archivos[i])); };
    c.appendChild(d);
  }
}
pintar();
document.getElementById('familia').onclick=async()=>{ await ctx.resume(); let t=ctx.currentTime+0.1; for(const e of D.efectos[estilo]){ const b=await buf(e.archivos[0]); sonar(b,0.6,t); t+=Math.max(0.9,b.duration+0.35);} };

// ---------------- ambientes (mismo programador que la app)
const CRUCE=1.5, MIN=8, FINAL=90;
const TEMPS=[['15 min',900],['30 min',1800],['1 hora',3600],['Toda la noche',36000]];
let temp=1800; const tc=document.getElementById('temps');
for(const [t,s] of TEMPS){ const b=document.createElement('button'); b.textContent=t; b.dataset.s=s; if(s===temp)b.className='on';
  b.onclick=()=>{temp=s;[...tc.children].forEach(x=>x.className=+x.dataset.s===s?'on':'');}; tc.appendChild(b);}
let actual=null;
function parar(){ if(!actual) return; const a=actual; actual=null; a.stop(); }
class Viva{
  constructor(amb, boton){ this.amb=amb; this.boton=boton; this.salida=ctx.createGain(); this.salida.connect(general);
    this.fuentes=[]; this.timers=[]; this.vivo=true; }
  async iniciar(){
    const ahora=ctx.currentTime;
    this.salida.gain.setValueAtTime(1,ahora);
    const fin=ahora+temp; this.fin=fin;
    this.salida.gain.setValueAtTime(1,Math.max(ahora,fin-FINAL));
    this.salida.gain.linearRampToValueAtTime(0,fin);
    this.timers.push(setTimeout(()=>{ if(actual===this) parar(); }, temp*1000+200));
    for(const c of this.amb.capas){ const b=await buf(c.src); const g=ctx.createGain(); g.connect(this.salida); this.vaiven(g); this.vuelta(b,g,ctx.currentTime+0.05,true); }
  }
  vaiven(g){ // volumen de la capa entre -4 y 0 dB, cambiando cada 15 a 40 s
    let t=ctx.currentTime; g.gain.setValueAtTime(1,t);
    const paso=()=>{ if(!this.vivo) return; const d=15+Math.random()*25; const db=-4*Math.random();
      g.gain.linearRampToValueAtTime(Math.pow(10,db/20), ctx.currentTime+d); this.timers.push(setTimeout(paso,d*1000)); };
    paso();
  }
  vuelta(b,g,t,primera){
    if(!this.vivo) return;
    const L=b.duration; const p=Math.random()*Math.max(0,L-CRUCE-MIN); const dur=L-p;
    const s=ctx.createBufferSource(); s.buffer=b; const v=ctx.createGain(); s.connect(v).connect(g);
    // fundidos de potencia constante (seno) con curva
    const n=32, sube=new Float32Array(n), baja=new Float32Array(n);
    for(let i=0;i<n;i++){ sube[i]=Math.sin(i/(n-1)*Math.PI/2); baja[i]=Math.cos(i/(n-1)*Math.PI/2); }
    v.gain.setValueCurveAtTime(sube,t,CRUCE);
    v.gain.setValueCurveAtTime(baja,t+dur-CRUCE,CRUCE);
    s.start(t,p); s.stop(t+dur+0.05); this.fuentes.push(s);
    s.onended=()=>{ this.fuentes=this.fuentes.filter(x=>x!==s); };
    const prox=t+dur-CRUCE;
    this.timers.push(setTimeout(()=>this.vuelta(b,g,prox,false), Math.max(0,(prox-ctx.currentTime-1.0)*1000)));
  }
  stop(){ this.vivo=false; this.timers.forEach(clearTimeout); const t=ctx.currentTime;
    this.salida.gain.cancelScheduledValues(t); this.salida.gain.setValueAtTime(this.salida.gain.value,t); this.salida.gain.linearRampToValueAtTime(0,t+1.2);
    this.fuentes.forEach(s=>{try{s.stop(t+1.3)}catch(e){}}); if(this.boton){this.boton.textContent='Después';this.boton.className='';} }
}
class Antes{ constructor(src,boton){this.src=src;this.boton=boton;}
  async iniciar(){ const b=await buf(this.src); const s=ctx.createBufferSource(); s.buffer=b; s.loop=true; this.g=ctx.createGain(); this.g.gain.value=0; s.connect(this.g).connect(general); s.start(); this.g.gain.linearRampToValueAtTime(1,ctx.currentTime+1); this.s=s; }
  stop(){ const t=ctx.currentTime; this.g.gain.linearRampToValueAtTime(0,t+0.8); this.s.stop(t+0.9); this.boton.textContent='Antes'; this.boton.className=''; } }
const ca=document.getElementById('ambientes');
for(const a of D.ambientes){
  const d=document.createElement('div'); d.className='tarjeta';
  d.innerHTML=`<div class="fila"><span>${a.titulo} <span class="pequeno">${a.capas.length} capa${a.capas.length>1?'s':''} de ${a.capas.map(c=>c.seg+' s').join(', ')}</span></span>${a.antes?'<button class="antes">Antes</button>':'<span class="pequeno">nuevo</span>'}<button class="despues">Después</button></div>`;
  const bd=d.querySelector('.despues');
  bd.onclick=async()=>{ await ctx.resume(); const era=actual; parar(); if(era&&era.boton===bd) return;
    actual=new Viva(a,bd); bd.textContent='Detener'; bd.className='on'; await actual.iniciar(); };
  const ba=d.querySelector('.antes');
  if(ba) ba.onclick=async()=>{ await ctx.resume(); const era=actual; parar(); if(era&&era.boton===ba) return;
    actual=new Antes(a.antes,ba); ba.textContent='Detener'; ba.className='on'; await actual.iniciar(); };
  ca.appendChild(d);
}
</script></body></html>
"""

if __name__ == "__main__":
    sys.exit(main())
