/// Lo que decidiste sobre tus avisos, guardado en la memoria común con la que
/// Matix aprende (`core/aprender`). Puro.
///
/// Cada tipo de aviso es un tema del área `avisos` (`avisos|aviso|<tipo>`) y
/// lo que respondiste a "¿Bajo este aviso?" queda como algo que le dijiste tú
/// (`Memoria.corregir`): se ve, se corrige, se olvida y se pausa desde "Lo que
/// Matix sabe de ti", igual que lo de Plata o Tareas.
library;

import '../aprender/memoria.dart';
import '../aprender/motor.dart';
import 'orden_dia.dart' show AjusteAprendido;

const kQueAviso = 'aviso';

/// Valores: suena como siempre, llega callado o se corre N minutos.
const kValorIgual = 'igual';
const kValorCallado = 'callado';
const _mover = 'mover:';

Tema temaAviso(String tipo) => Tema(AreaAprender.avisos, kQueAviso, tipo);

/// La respuesta como valor de la memoria. `null` ("No") es "suena igual".
String valorDeAjuste(AjusteAprendido? a) {
  if (a == null) return kValorIgual;
  if (a.callado) return kValorCallado;
  return a.minutos == 0 ? kValorIgual : '$_mover${a.minutos}';
}

/// El ajuste que aplica un valor; null si suena como siempre.
AjusteAprendido? ajusteDeValor(String v) {
  if (v == kValorCallado) return const AjusteAprendido(callado: true);
  if (v.startsWith(_mover)) {
    final m = int.tryParse(v.substring(_mover.length)) ?? 0;
    return m == 0 ? null : AjusteAprendido(minutos: m);
  }
  return null;
}

/// Minutos que corre un valor (0 si no corre).
int minutosDeValor(String v) => ajusteDeValor(v)?.minutos ?? 0;

/// Lo que decidiste, por tipo. En pausa (avisos o todo) no se aplica nada:
/// los avisos suenan como siempre.
Map<String, AjusteAprendido> ajustesDeMemoria(Memoria m) {
  if (m.estaPausada(AreaAprender.avisos)) return const {};
  return {
    for (final e in m.fijados.entries)
      if (tipoDeClave(e.key) case final tipo?)
        if (ajusteDeValor(e.value.valor) case final a?) tipo: a,
  };
}

/// Los tipos sobre los que ya respondiste algo (sí, a otra hora o no).
Set<String> respondidos(Memoria m) => {
  for (final k in m.fijados.keys) ?tipoDeClave(k),
};

/// El tipo de aviso de una clave de la memoria, o null si es de otra área.
String? tipoDeClave(String clave) {
  final pre = temaAviso('').clave;
  return clave.startsWith(pre) ? clave.substring(pre.length) : null;
}

/// Pasa a la memoria común lo que se guardaba aparte (ronda 3): cada tipo
/// que ya respondiste queda como dicho por ti, con su ajuste o "suena igual".
/// No pisa lo que ya esté en la memoria. Gian no vuelve a ver la pregunta.
Memoria migrarAvisos(
  Memoria m, {
  required Map<String, AjusteAprendido> ajustes,
  required Set<String> preguntados,
  required DateTime ahora,
}) {
  var out = m;
  for (final tipo in {...preguntados, ...ajustes.keys}) {
    final t = temaAviso(tipo);
    if (out.fijado(t) != null) continue;
    out = out.corregir(t, valorDeAjuste(ajustes[tipo]), ahora);
  }
  return out;
}
