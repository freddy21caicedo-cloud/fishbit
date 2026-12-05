/// Entidad inmutable de Cliente (Comprador mayorista o minorista)
class Client {
  final String id;
  final String empresaId;
  final String nombre;
  final String? cedulaNit;
  final String? telefono;
  final String? email;
  final String? direccion;
  final DateTime creadoEn;

  const Client({
    required this.id,
    required this.empresaId,
    required this.nombre,
    this.cedulaNit,
    this.telefono,
    this.email,
    this.direccion,
    required this.creadoEn,
  });

  Client copyWith({
    String? id,
    String? empresaId,
    String? nombre,
    String? cedulaNit,
    String? telefono,
    String? email,
    String? direccion,
    DateTime? creadoEn,
  }) {
    return Client(
      id: id ?? this.id,
      empresaId: empresaId ?? this.empresaId,
      nombre: nombre ?? this.nombre,
      cedulaNit: cedulaNit ?? this.cedulaNit,
      telefono: telefono ?? this.telefono,
      email: email ?? this.email,
      direccion: direccion ?? this.direccion,
      creadoEn: creadoEn ?? this.creadoEn,
    );
  }

  factory Client.fromJson(Map<String, dynamic> json) {
    final rawDate = json['creado_en']?.toString();
    return Client(
      id: json['id']?.toString() ?? '',
      empresaId: json['empresa_id']?.toString() ?? '',
      nombre: json['nombre']?.toString() ?? '',
      cedulaNit: json['cedula_nit']?.toString(),
      telefono: json['telefono']?.toString(),
      email: json['email']?.toString(),
      direccion: json['direccion']?.toString(),
      creadoEn: rawDate != null
          ? DateTime.tryParse(rawDate) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'empresa_id': empresaId,
        'nombre': nombre.trim(),
        if (cedulaNit != null && cedulaNit!.trim().isNotEmpty)
          'cedula_nit': cedulaNit!.trim(),
        if (telefono != null && telefono!.trim().isNotEmpty)
          'telefono': telefono!.trim(),
        if (email != null && email!.trim().isNotEmpty) 'email': email!.trim(),
        if (direccion != null && direccion!.trim().isNotEmpty)
          'direccion': direccion!.trim(),
      };
}
