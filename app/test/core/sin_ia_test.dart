import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Matix va sin IA en ningún sentido (decisión del 26-dic-2026). Esta prueba
/// falla si `app/lib` o `supabase/functions` vuelven a nombrar a un proveedor
/// de IA o a llamar a un host fuera de los permitidos.
///
/// Para sumar un host legítimo nuevo (un servicio sin IA), agrégalo a
/// [_hostsPermitidos] con una línea que diga para qué es.

/// Proveedores y piezas de IA: nombres, SDKs, claves y modelos. Se buscan
/// como palabra (sin distinguir mayúsculas) en el código y los comentarios.
const _palabrasIa = [
  'openai',
  'anthropic',
  'claude',
  'chatgpt',
  'gpt',
  'whisper',
  'elevenlabs',
  'gemini',
  'generativelanguage',
  'mistral',
  'cohere',
  'ollama',
  'groq',
  'deepseek',
  'perplexity',
  'tavily',
  'huggingface',
  'openrouter',
  'replicate',
  'llm',
  'llms',
];

/// Menciones legítimas que no son IA: archivo (desde la raíz del repo) y la
/// palabra que se permite ahí.
const _excepciones = <String, Set<String>>{
  // «chatgpt» y «claude» son comercios: un gasto en esas suscripciones se
  // clasifica como Software.
  'app/lib/features/finanzas/domain/captura_rapida.dart': {'chatgpt', 'claude'},
};

/// El conector de Claude (`docs/Conector_Claude.md`, pedido por Gian el
/// 26-dic-2026) no llama a ninguna IA: es Claude quien lo llama a él, con la
/// clave de Gian, y solo lee. Puede nombrarlo y aceptar sus orígenes web; todo
/// lo demás (otros proveedores, otros hosts) se revisa igual que en el resto.
const _carpetaConector = 'supabase/functions/matix-conector/';
const _palabrasConector = {'claude', 'anthropic'};
const _origenesConector = {'claude.ai', 'claude.com'};

bool _excepcionConector(String ruta, String palabra) =>
    ruta.startsWith(_carpetaConector) && _palabrasConector.contains(palabra);

bool _origenConector(String ruta, String host) =>
    ruta.startsWith(_carpetaConector) &&
    _origenesConector.any((p) => host == p || host.endsWith('.$p'));

/// Hosts a los que la app y las funciones pueden llamar.
const _hostsPermitidos = {
  // Supabase (datos, RPC, Edge Functions, Storage).
  'supabase.co',
  // Google Calendar y su OAuth.
  'www.googleapis.com',
  'oauth2.googleapis.com',
  'accounts.google.com',
  // Firebase Cloud Messaging (push de los avisos).
  'fcm.googleapis.com',
  // Clima del asistente.
  'api.open-meteo.com',
  'geocoding-api.open-meteo.com',
  // Tipo de cambio (y su respaldo).
  'open.er-api.com',
  'cdn.jsdelivr.net',
  // Wikipedia en las respuestas del asistente.
  'es.wikipedia.org',
  // Ejemplo en un comentario.
  'example.com',
};

final _reHostUrl = RegExp(r'''https?://([A-Za-z0-9.\-]+)''');
final _reHostUri = RegExp(r'''Uri\.https?\(\s*['"]([A-Za-z0-9.\-]+)['"]''');

bool _permitido(String host) {
  final h = host.toLowerCase();
  return _hostsPermitidos.any((p) => h == p || h.endsWith('.$p'));
}

/// Archivos de código a revisar, con su ruta desde la raíz del repo.
List<(String, String)> _archivos() {
  final out = <(String, String)>[];
  void recorrer(String dir, String relRaiz, Set<String> ext) {
    final d = Directory(dir);
    if (!d.existsSync()) return;
    for (final f in d.listSync(recursive: true).whereType<File>()) {
      final ruta = f.path.replaceAll(r'\', '/');
      if (!ext.any(ruta.endsWith)) continue;
      final rel = '$relRaiz${ruta.substring(dir.length)}';
      out.add((rel, f.readAsStringSync()));
    }
  }

  // `flutter test` corre desde app/.
  recorrer('lib', 'app/lib', {'.dart'});
  recorrer('../supabase/functions', 'supabase/functions', {'.ts', '.js'});
  return out;
}

void main() {
  final archivos = _archivos();

  test('hay código que revisar (las rutas siguen bien)', () {
    expect(archivos.where((a) => a.$1.startsWith('app/lib')), isNotEmpty);
    expect(
      archivos.where((a) => a.$1.startsWith('supabase/functions')),
      isNotEmpty,
    );
  });

  test('nada nombra a un proveedor de IA', () {
    final reglas = {
      for (final p in _palabrasIa)
        p: RegExp('(?<![A-Za-z0-9])$p(?![A-Za-z])', caseSensitive: false),
    };
    final hallazgos = <String>[];
    for (final (ruta, texto) in archivos) {
      final lineas = texto.split('\n');
      for (var i = 0; i < lineas.length; i++) {
        for (final MapEntry(key: palabra, value: re) in reglas.entries) {
          if (!re.hasMatch(lineas[i])) continue;
          if (_excepciones[ruta]?.contains(palabra) ?? false) continue;
          if (_excepcionConector(ruta, palabra)) continue;
          hallazgos.add('$ruta:${i + 1} nombra «$palabra»');
        }
      }
    }
    expect(
      hallazgos,
      isEmpty,
      reason: 'Matix va sin IA:\n${hallazgos.join('\n')}',
    );
  });

  test('solo se llama a hosts permitidos', () {
    final hallazgos = <String>[];
    for (final (ruta, texto) in archivos) {
      final hosts = {
        for (final m in _reHostUrl.allMatches(texto)) m.group(1)!,
        for (final m in _reHostUri.allMatches(texto)) m.group(1)!,
      };
      for (final h in hosts) {
        if (!_permitido(h) && !_origenConector(ruta, h)) {
          hallazgos.add('$ruta llama a $h');
        }
      }
    }
    expect(hallazgos, isEmpty, reason: hallazgos.join('\n'));
  });

  test('la prueba detecta lo que debe', () {
    expect(_permitido('jtx.supabase.co'), isTrue);
    expect(_permitido('api.openai.com'), isFalse);
    expect(_permitido('supabase.co.malo.com'), isFalse);
    final re = RegExp('(?<![A-Za-z0-9])gpt(?![A-Za-z])', caseSensitive: false);
    expect(re.hasMatch("model: 'gpt-4o-mini'"), isTrue);
    expect(re.hasMatch('egipto'), isFalse);
    // La excepción del conector es solo para su carpeta y solo para Claude.
    expect(_excepcionConector('$_carpetaConector/index.ts', 'claude'), isTrue);
    expect(_excepcionConector('$_carpetaConector/index.ts', 'openai'), isFalse);
    expect(_excepcionConector('app/lib/main.dart', 'claude'), isFalse);
    expect(
      _origenConector('supabase/functions/otra/index.ts', 'claude.ai'),
      isFalse,
    );
  });
}
