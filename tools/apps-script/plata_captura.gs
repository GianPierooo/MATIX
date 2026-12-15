/**
 * Matix · Plata — captura automática por correo.
 *
 * Este script vive en TU cuenta de Google (script.google.com) y lee solo los
 * correos de tus bancos. Cada 5 minutos manda los nuevos a Matix, que los
 * convierte en movimientos. Nadie más ve tu correo: no hay servidor de
 * terceros ni IA. Instrucciones paso a paso en LEEME.md (misma carpeta).
 *
 * Lo único privado es la clave PLATA_SECRETO, que va en
 * Configuración del proyecto → Propiedades de la secuencia de comandos.
 * Nunca la pegues en el código.
 */

// Dirección de la función de Matix (no es secreta).
var URL_MATIX = 'https://jtxlkwhgqeubvgfwmwcd.supabase.co/functions/v1/plata-captura';

// Solo estos remitentes. Agrega otros aquí si tu banco usa otro correo.
var REMITENTES = [
  'notificaciones@notificacionesbcp.com.pe',
  'servicioalcliente@netinterbank.com.pe',
  'no-reply@servicioalcliente.sip.pe',
  'no-reply@operaciones.agora.pe'
];

var DIAS_AL_INSTALAR = 30;
var MAX_TEXTO = 8000;
var LOTE = 50;

/** Corre esto UNA vez: programa la revisión cada 5 min e importa 30 días. */
function instalar() {
  secreto_(); // falla claro si falta la clave
  ScriptApp.getProjectTriggers().forEach(function (t) {
    if (t.getHandlerFunction() === 'revisar') ScriptApp.deleteTrigger(t);
  });
  ScriptApp.newTrigger('revisar').timeBased().everyMinutes(5).create();
  var r = enviar_(DIAS_AL_INSTALAR, true);
  Logger.log('Listo. Importé ' + r.enviados + ' correos de los últimos ' +
             DIAS_AL_INSTALAR + ' días (' + r.nuevos + ' nuevos). ' +
             'Desde ahora reviso tu correo cada 5 minutos.');
}

/** Lo llama el activador cada 5 minutos. */
function revisar() {
  enviar_(2, false);
}

/** Para apagarlo: borra el activador. */
function desinstalar() {
  ScriptApp.getProjectTriggers().forEach(function (t) {
    if (t.getHandlerFunction() === 'revisar') ScriptApp.deleteTrigger(t);
  });
  Logger.log('Apagado. Ya no reviso tu correo.');
}

function secreto_() {
  var s = PropertiesService.getScriptProperties().getProperty('PLATA_SECRETO');
  if (!s) {
    throw new Error('Falta la clave PLATA_SECRETO en Configuración del proyecto → ' +
                    'Propiedades de la secuencia de comandos. Mira el LEEME.');
  }
  return s;
}

function consulta_(dias) {
  return 'from:(' + REMITENTES.join(' OR ') + ') newer_than:' + dias + 'd';
}

/** Busca los correos y los manda en lotes. La función ignora los repetidos. */
function enviar_(dias, importacion) {
  var secreto = secreto_();
  var props = PropertiesService.getScriptProperties();
  var vistos = JSON.parse(props.getProperty('VISTOS') || '{}');
  var ahora = Date.now();
  var pendientes = [];
  var inicio = 0;
  while (true) {
    var hilos = GmailApp.search(consulta_(dias), inicio, 100);
    if (!hilos.length) break;
    hilos.forEach(function (h) {
      h.getMessages().forEach(function (m) {
        var id = m.getId();
        if (vistos[id] || m.getDate().getTime() < ahora - dias * 864e5) return;
        pendientes.push({
          id: id,
          de: m.getFrom(),
          asunto: m.getSubject(),
          texto: (m.getPlainBody() || '').slice(0, MAX_TEXTO),
          fecha: m.getDate().toISOString()
        });
      });
    });
    if (hilos.length < 100) break;
    inicio += 100;
  }

  var r = { enviados: 0, nuevos: 0 };
  // Aunque no haya correos, se avisa a Matix que el script sigue vivo.
  for (var i = 0; i < Math.max(pendientes.length, 1); i += LOTE) {
    var lote = pendientes.slice(i, i + LOTE);
    var resp = UrlFetchApp.fetch(URL_MATIX, {
      method: 'post',
      contentType: 'application/json',
      headers: { 'x-plata-secreto': secreto },
      payload: JSON.stringify({ correos: lote, importacion: importacion }),
      muteHttpExceptions: true
    });
    if (resp.getResponseCode() !== 200) {
      throw new Error('Matix respondió ' + resp.getResponseCode() +
                      '. Revisa la clave PLATA_SECRETO.');
    }
    var cuerpo = JSON.parse(resp.getContentText());
    r.enviados += lote.length;
    r.nuevos += cuerpo.nuevos || 0;
    lote.forEach(function (c) { vistos[c.id] = ahora; });
  }

  // Solo recuerda los ids de los últimos 3 días (no crece sin fin).
  Object.keys(vistos).forEach(function (id) {
    if (vistos[id] < ahora - 3 * 864e5) delete vistos[id];
  });
  props.setProperty('VISTOS', JSON.stringify(vistos));
  return r;
}
