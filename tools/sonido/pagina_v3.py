"""Página para escuchar la ronda 3 de sonidos de Matix, en un solo archivo y
sin internet: salida/escuchar_v3.html. Corta a propósito:

- Ambientes: "Ronda 2" y "Ahora" (ronda 3) con el mismo programador que la
  app, y "Para dormir" con la bajada de 30 min apretada en 1 minuto para
  poder oírla.
- Despertar: la frase de la alarma con la subida de 60 s.
- Avisos: 3 candidatos y "guardado" para comparar, normal y como en el
  bolsillo.
"""

from __future__ import annotations

import base64
import json
import sys
from pathlib import Path

RAIZ = Path(__file__).resolve().parent
ASSETS = RAIZ.parent.parent / "app" / "assets" / "sonido"
SALIDA = RAIZ / "salida"
R3 = SALIDA / "r3"

# capa, segundos, cuánto baja para dormir (igual que ambientes.dart)
AMBIENTES = [
    ("lluvia", "Lluvia", [("cortina", 19, -10), ("gotas", 31, -14), ("fondo", 43, -4)]),
    ("mar", "Mar", [("olas", 37, -8), ("resaca", 23, -14), ("fondo", 41, -4)]),
    ("marron", "Ruido marrón", [("base", 23, -8), ("hondo", 17, -3)]),
    ("noche", "Noche tranquila", [("grillos", 29, -14), ("coro", 37, -12), ("viento", 47, -5)]),
    ("concentracion", "Concentración", [("a", 19, -6), ("b", 23, -9), ("c", 29, -12)]),
    ("fondo", "Fondo suave", [("pad", 30, -5), ("voces", 41, -10), ("aire", 17, -14)]),
]
AVISOS = [("campanita", "Campanita"), ("tatan", "Ta-tán"), ("pasos", "Tres pasos")]


def b64(ruta: Path, tipo: str) -> str:
    return f"data:{tipo};base64," + base64.b64encode(ruta.read_bytes()).decode()


def main() -> int:
    datos: dict = {"ambientes": [], "avisos": []}
    for clave, titulo, capas in AMBIENTES:
        a = {"titulo": titulo, "antes": [], "ahora": []}
        for c, seg, db in capas:
            a["antes"].append({"seg": seg, "db": db, "src": b64(SALIDA / "v2_capas" / f"{clave}_{c}.m4a", "audio/mp4")})
            a["ahora"].append({"seg": seg, "db": db, "src": b64(ASSETS / "ambientes" / f"{clave}_{c}.m4a", "audio/mp4")})
        datos["ambientes"].append(a)
    datos["despertar"] = b64(R3 / "despertar_subida.ogg", "audio/ogg")
    for clave, titulo in AVISOS:
        datos["avisos"].append({"titulo": titulo, "src": b64(R3 / f"aviso_{clave}.ogg", "audio/ogg")})
    datos["avisos"].append({"titulo": "Guardado (el de hoy, para comparar)",
                            "src": b64(ASSETS / "calido" / "guardado_1.wav", "audio/wav")})
    html = PLANTILLA.replace("__DATOS__", json.dumps(datos))
    destino = SALIDA / "escuchar_v3.html"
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
<h1>Sonidos de Matix: ronda 3</h1>
<p>Usa audífonos o un parlante. El volumen de abajo afecta a todo.</p>
<div class="tarjeta"><div class="pequeno">Volumen</div><input id="vol" type="range" min="0" max="1" step="0.01" value="0.7"></div>

<h2>Ambientes</h2>
<p>"Ronda 2" es la versión que ya escuchaste. "Ahora" es la nueva: menos áspera, sin golpes y con el estéreo bien puesto. "Para dormir" baja y oscurece el sonido. En la app eso toma 30 minutos; aquí pasa en 1 minuto para que lo notes.</p>
<div id="ambientes"></div>

<h2>Despertar</h2>
<p>La frase de la alarma empieza muy bajito y llega a su volumen en 60 segundos. Si algo falla, suena el tono del sistema, como hoy. Es solo una propuesta: la alarma es de Sueño.</p>
<div class="tarjeta"><div class="fila"><span>Despertar con subida (90 s)</span><button id="desp">Escuchar</button></div></div>

<h2>Avisos</h2>
<p>Tres candidatos para el sonido propio de los avisos, y "guardado" para comparar. "En el bolsillo" lo hace sonar como con tela encima y por el parlante del celular.</p>
<div id="avisos"></div>
</main>
<script>
const D = __DATOS__;
const ctx = new (window.AudioContext||window.webkitAudioContext)();
const general = ctx.createGain(); general.connect(ctx.destination);
const vol = document.getElementById('vol');
general.gain.value = +vol.value; vol.oninput = () => general.gain.value = +vol.value;
const cache = new Map();
async function buf(src){ if(!cache.has(src)) cache.set(src, fetch(src).then(r=>r.arrayBuffer()).then(b=>ctx.decodeAudioData(b))); return cache.get(src); }

const CRUCE=1.5, MIN=8;
let actual=null;
function parar(){ if(!actual) return; const a=actual; actual=null; a.stop(); }
class Viva{
  constructor(capas, boton, dormir){ this.capas=capas; this.boton=boton; this.dormir=dormir; this.texto=boton.textContent;
    this.salida=ctx.createGain(); this.salida.connect(general); this.fuentes=[]; this.timers=[]; this.vivo=true; }
  async iniciar(){
    for(const c of this.capas){ const b=await buf(c.src); const g=ctx.createGain(); const d=ctx.createGain(); g.connect(d).connect(this.salida);
      if(this.dormir){ // curva suave (smoothstep) de 0 a c.db en 60 s
        const n=64, cur=new Float32Array(n); for(let i=0;i<n;i++){const x=i/(n-1); const k=x*x*(3-2*x); cur[i]=Math.pow(10,c.db*k/20);}
        d.gain.setValueCurveAtTime(cur, ctx.currentTime+0.05, 60); }
      this.vaiven(g); this.vuelta(b,g,ctx.currentTime+0.05); }
  }
  vaiven(g){ g.gain.setValueAtTime(1,ctx.currentTime);
    const paso=()=>{ if(!this.vivo) return; const d=15+Math.random()*25; const db=-3*Math.random();
      g.gain.linearRampToValueAtTime(Math.pow(10,db/20), ctx.currentTime+d); this.timers.push(setTimeout(paso,d*1000)); };
    paso(); }
  vuelta(b,g,t){
    if(!this.vivo) return;
    const L=b.duration; const p=Math.random()*Math.max(0,L-CRUCE-MIN); const dur=L-p;
    const s=ctx.createBufferSource(); s.buffer=b; const v=ctx.createGain(); s.connect(v).connect(g);
    const n=32, sube=new Float32Array(n), baja=new Float32Array(n);
    for(let i=0;i<n;i++){ sube[i]=Math.sin(i/(n-1)*Math.PI/2); baja[i]=Math.cos(i/(n-1)*Math.PI/2); }
    v.gain.setValueCurveAtTime(sube,t,CRUCE); v.gain.setValueCurveAtTime(baja,t+dur-CRUCE,CRUCE);
    s.start(t,p); s.stop(t+dur+0.05); this.fuentes.push(s); s.onended=()=>{ this.fuentes=this.fuentes.filter(x=>x!==s); };
    const prox=t+dur-CRUCE;
    this.timers.push(setTimeout(()=>this.vuelta(b,g,prox), Math.max(0,(prox-ctx.currentTime-1.0)*1000)));
  }
  stop(){ this.vivo=false; this.timers.forEach(clearTimeout); const t=ctx.currentTime;
    this.salida.gain.setValueAtTime(this.salida.gain.value,t); this.salida.gain.linearRampToValueAtTime(0,t+1.2);
    this.fuentes.forEach(s=>{try{s.stop(t+1.3)}catch(e){}}); this.boton.textContent=this.texto; this.boton.className=''; }
}
class Uno{ constructor(src,boton,bolsillo){this.src=src;this.boton=boton;this.bolsillo=bolsillo;this.texto=boton.textContent;}
  async iniciar(){ const b=await buf(this.src); const s=ctx.createBufferSource(); s.buffer=b; let n=s;
    if(this.bolsillo){ const lp=ctx.createBiquadFilter(); lp.type='highshelf'; lp.frequency.value=2000; lp.gain.value=-6;
      const hp=ctx.createBiquadFilter(); hp.type='highpass'; hp.frequency.value=400; hp.Q.value=0.7; n.connect(lp); lp.connect(hp); n=hp; }
    n.connect(general); s.start(); this.s=s; s.onended=()=>{ if(actual===this){ actual=null; this.reset(); } }; }
  reset(){ this.boton.textContent=this.texto; this.boton.className=''; }
  stop(){ try{this.s.stop()}catch(e){} this.reset(); } }
function boton(b, crear){ b.onclick=async()=>{ await ctx.resume(); const era=actual; parar(); if(era&&era.boton===b) return;
  actual=crear(); b.textContent='Detener'; b.className='on'; await actual.iniciar(); }; }

const ca=document.getElementById('ambientes');
for(const a of D.ambientes){
  const d=document.createElement('div'); d.className='tarjeta';
  d.innerHTML=`<div class="fila"><span>${a.titulo}</span><button>Ronda 2</button><button>Ahora</button><button>Para dormir</button></div>`;
  const [b1,b2,b3]=d.querySelectorAll('button');
  boton(b1,()=>new Viva(a.antes,b1,false)); boton(b2,()=>new Viva(a.ahora,b2,false)); boton(b3,()=>new Viva(a.ahora,b3,true));
  ca.appendChild(d);
}
const bd=document.getElementById('desp'); boton(bd,()=>new Uno(D.despertar,bd,false));
const cv=document.getElementById('avisos');
for(const a of D.avisos){
  const d=document.createElement('div'); d.className='tarjeta';
  d.innerHTML=`<div class="fila"><span>${a.titulo}</span><button>Escuchar</button><button>En el bolsillo</button></div>`;
  const [x,y]=d.querySelectorAll('button'); boton(x,()=>new Uno(a.src,x,false)); boton(y,()=>new Uno(a.src,y,true));
  cv.appendChild(d);
}
</script></body></html>
"""

if __name__ == "__main__":
    sys.exit(main())
