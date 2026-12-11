/// Persona que el usuario agregó a sus contactos
/// (`users/{uid}/contacts/{contactUid}`). La relación es unidireccional:
/// agregar a alguien no requiere su aceptación ni le da acceso a nada
/// salvo a las historias que el usuario publique para "Mis contactos".
class Contact {
  const Contact({required this.uid, this.addedAt, this.alias});

  final String uid;
  final DateTime? addedAt;

  /// Nombre personalizado opcional (reservado; hoy no se edita en la app).
  final String? alias;
}
