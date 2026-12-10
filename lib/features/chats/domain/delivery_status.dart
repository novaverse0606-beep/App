import 'chat.dart';
import 'message.dart';

/// Indicador de estado de un mensaje propio.
enum DeliveryStatus { pending, sent, delivered, read }

/// Calcula el estado de [message] a partir de las marcas por miembro del
/// [chat]. Un mensaje está "leído" cuando **todos** los demás miembros lo
/// leyeron (en canales solo se indica enviado).
DeliveryStatus deliveryStatusOf(Message message, Chat chat) {
  final sentAt = message.createdAt;
  if (message.isPending || sentAt == null) return DeliveryStatus.pending;
  if (chat.type == ChatType.channel) return DeliveryStatus.sent;

  final others = chat.members.where((m) => m != message.senderId);
  if (others.isEmpty) return DeliveryStatus.sent;

  bool reached(DateTime? mark) => mark != null && !mark.isBefore(sentAt);

  var allRead = true;
  var allDelivered = true;
  for (final uid in others) {
    final state = chat.memberState[uid];
    final read = reached(state?.readAt);
    if (!read) allRead = false;
    if (!read && !reached(state?.deliveredAt)) allDelivered = false;
  }
  if (allRead) return DeliveryStatus.read;
  if (allDelivered) return DeliveryStatus.delivered;
  return DeliveryStatus.sent;
}
