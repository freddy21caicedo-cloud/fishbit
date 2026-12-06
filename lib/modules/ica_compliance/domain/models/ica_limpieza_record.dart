import 'package:uuid/uuid.dart';

enum AreaLimpiezaIca {
  pediluviosEntrada,
  rodiluvioArco,
  redesSalabardos,
  bodegaAlimento,
  tanquesCuarentena,
  equiposCosecha,
  estanquesSecado,
  otra,
}

extension AreaLimpiezaIcaExt on AreaLimpiezaIca {
  String get label {
    switch (this) {
      case AreaLimpiezaIca.pediluviosEntrada:
        return 'Pediluvios de Entrada';
      case AreaLimpiezaIca.rodiluvioArco:
        return 'Rodiluvio / Arco de Aspersión';
      case AreaLimpiezaIca.redesSalabardos:
        return 'Redes, Salabardos y Baldes';
      case AreaLimpiezaIca.bodegaAlimento:
        return 'Bodega de Alimento e Insumos';
      case AreaLimpiezaIca.tanquesCuarentena:
        return 'Tanques de Cuarentena / Laboratorio';
      case AreaLimpiezaIca.equiposCosecha:
        return 'Equipos y Canastas de Cosecha';
      case AreaLimpiezaIca.estanquesSecado:
        return 'Estanques en Encalado / Secado';
      case AreaLimpiezaIca.otra:
        return 'Otra Área o Equipo';
    }
  }

  static AreaLimpiezaIca fromString(String? val) {
    if (val == null) return AreaLimpiezaIca.pediluviosEntrada;
    final v = val.toUpperCase();
    if (v.contains('PEDILUVIO')) return AreaLimpiezaIca.pediluviosEntrada;
    if (v.contains('RODILUVIO') || v.contains('ARCO')) return AreaLimpiezaIca.rodiluvioArco;
    if (v.contains('RED') || v.contains('SALABARDO')) return AreaLimpiezaIca.redesSalabardos;
    if (v.contains('BODEGA')) return AreaLimpiezaIca.bodegaAlimento;
    if (v.contains('CUARENTENA') || v.contains('TANQUE')) return AreaLimpiezaIca.tanquesCuarentena;
    if (v.contains('COSECHA') || v.contains('CANASTA')) return AreaLimpiezaIca.equiposCosecha;
    if (v.contains('ESTANQUE') || v.contains('SECADO') || v.contains('ENCALADO')) return AreaLimpiezaIca.estanquesSecado;
    return AreaLimpiezaIca.otra;
  }
}

class IcaLimpiezaRecord {
  final String id;
  final String empresaId;
  final String unidadAcuicolaId;
  final DateTime fecha;
  final String hora;
  final AreaLimpiezaIca tipoArea;
  final String areaEspecifica;
  final String procedimientoRealizado;
  final String desinfectanteUtilizado;
  final String concentracionDosis;
  final int tiempoContactoMinutos;
  final String frecuencia;
  final bool lavadoPrevioAgua;
  final bool verificacionVisual;
  final String responsable;
  final String? supervisadoPor;
  final String? observaciones;
  final DateTime createdAt;

  IcaLimpiezaRecord({
    String? id,
    required this.empresaId,
    required this.unidadAcuicolaId,
    required this.fecha,
    this.hora = '07:30',
    required this.tipoArea,
    required this.areaEspecifica,
    required this.procedimientoRealizado,
    this.desinfectanteUtilizado = 'Amonio Cuaternario 5ta Gen',
    this.concentracionDosis = '400 ppm (4 ml/L)',
    this.tiempoContactoMinutos = 15,
    this.frecuencia = 'Diaria',
    this.lavadoPrevioAgua = true,
    this.verificacionVisual = true,
    required this.responsable,
    this.supervisadoPor,
    this.observaciones,
    DateTime? createdAt,
  })  : id = id ?? const Uuid().v4(),
        createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'empresa_id': empresaId,
      'unidad_acuicola_id': unidadAcuicolaId,
      'fecha': fecha.toIso8601String().split('T')[0],
      'hora': hora,
      'tipo_area': tipoArea.label,
      'area_especifica': areaEspecifica,
      'procedimiento_realizado': procedimientoRealizado,
      'desinfectante_utilizado': desinfectanteUtilizado,
      'concentracion_dosis': concentracionDosis,
      'tiempo_contacto_minutos': tiempoContactoMinutos,
      'frecuencia': frecuencia,
      'lavado_previo_agua': lavadoPrevioAgua,
      'verificacion_visual': verificacionVisual,
      'responsable': responsable,
      'supervisado_por': supervisadoPor,
      'observaciones': observaciones,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory IcaLimpiezaRecord.fromJson(Map<String, dynamic> json) {
    final areaRaw = json['tipo_area'] as String? ?? json['area_especifica'] as String?;
    final parsedArea = AreaLimpiezaIcaExt.fromString(areaRaw);
    return IcaLimpiezaRecord(
      id: json['id'] as String? ?? const Uuid().v4(),
      empresaId: json['empresa_id'] as String? ?? '',
      unidadAcuicolaId: json['unidad_acuicola_id'] as String? ?? '',
      fecha: DateTime.tryParse(json['fecha'] as String? ?? '') ?? DateTime.now(),
      hora: json['hora'] as String? ?? '07:30',
      tipoArea: parsedArea,
      areaEspecifica: json['area_especifica'] as String? ?? parsedArea.label,
      procedimientoRealizado: json['procedimiento_realizado'] as String? ?? 'Lavado y desinfección operativa',
      desinfectanteUtilizado: json['desinfectante_utilizado'] as String? ?? 'Amonio Cuaternario',
      concentracionDosis: json['concentracion_dosis'] as String? ?? '400 ppm',
      tiempoContactoMinutos: (json['tiempo_contacto_minutos'] as num?)?.toInt() ?? 15,
      frecuencia: json['frecuencia'] as String? ?? 'Diaria',
      lavadoPrevioAgua: json['lavado_previo_agua'] != false,
      verificacionVisual: json['verificacion_visual'] != false,
      responsable: json['responsable'] as String? ?? 'Operario de Turno',
      supervisadoPor: json['supervisado_por'] as String?,
      observaciones: json['observaciones'] as String?,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now(),
    );
  }
}
