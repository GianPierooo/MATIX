import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

/// Idioma de toda la app: español de Perú. Sin esto, los textos del sistema
/// (selector de fecha y hora, "Back", "Popup menu", lectores de pantalla)
/// salían en inglés y la semana del calendario empezaba en domingo.
const Locale localeMatix = Locale('es', 'PE');

const List<Locale> localesMatix = [localeMatix, Locale('es')];

const List<LocalizationsDelegate<dynamic>> delegadosIdioma = [
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];
