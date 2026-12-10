import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/ai_events.dart';

/// Sumidero de eventos de IA. Mientras AI_CORE no esté activado (Etapa 8)
/// los eventos se descartan explícitamente: ninguna conversación se procesa.
final aiEventSinkProvider = Provider<AiEventSink>(
  (ref) => const DiscardingAiEventSink(),
);

class DiscardingAiEventSink implements AiEventSink {
  const DiscardingAiEventSink();

  @override
  void add(AiEvent event) {}
}
