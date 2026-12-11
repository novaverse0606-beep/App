import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reloj inyectable: las pruebas controlan el tiempo de grabación y la
/// caducidad de las historias.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
