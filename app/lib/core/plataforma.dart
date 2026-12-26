import 'package:flutter/foundation.dart';

/// `true` solo en Android. Lo propio de Android (widgets de inicio, alarmas,
/// APK por URL firmada) se esconde o se salta en iPhone con esto.
///
/// Usa `defaultTargetPlatform` (no `dart:io`) para que los tests puedan
/// simular iOS con `debugDefaultTargetPlatformOverride`.
bool get esAndroid =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// `true` solo en iPhone (mismo criterio que [esAndroid]).
bool get esIos => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
