enum SalePresentation {
  vivo,
  medioEviscerado,
  evisceradoCompleto;

  String get label {
    switch (this) {
      case SalePresentation.vivo:
        return 'Pescado Vivo';
      case SalePresentation.medioEviscerado:
        return 'Media Tripa';
      case SalePresentation.evisceradoCompleto:
        return 'Eviscerado Completo';
    }
  }

  String get shortLabel {
    switch (this) {
      case SalePresentation.vivo:
        return 'Vivo';
      case SalePresentation.medioEviscerado:
        return 'Media Tripa';
      case SalePresentation.evisceradoCompleto:
        return 'Eviscerado';
    }
  }

  double get defaultMermaPct {
    switch (this) {
      case SalePresentation.vivo:
        return 0.0;
      case SalePresentation.medioEviscerado:
        return 10.0;
      case SalePresentation.evisceradoCompleto:
        return 16.5;
    }
  }

  static SalePresentation fromString(String? val) {
    if (val == null) return SalePresentation.vivo;
    switch (val.toLowerCase().trim()) {
      case 'medio_eviscerado':
      case 'medio eviscerado':
      case 'medioeviscerado':
      case 'media tripa':
      case 'media_tripa':
        return SalePresentation.medioEviscerado;
      case 'eviscerado_completo':
      case 'eviscerado completo':
      case 'eviscerado':
      case 'evisceradocompleto':
        return SalePresentation.evisceradoCompleto;
      case 'vivo':
      default:
        return SalePresentation.vivo;
    }
  }

  String toDbString() {
    switch (this) {
      case SalePresentation.vivo:
        return 'vivo';
      case SalePresentation.medioEviscerado:
        return 'medio_eviscerado';
      case SalePresentation.evisceradoCompleto:
        return 'eviscerado_completo';
    }
  }
}

/// Entidad inmutable de Venta y Cosecha con cálculo de utilidad neta, COGS, cartera y rendimiento de merma
class BatchSale {
  final String id;
  final String empresaId;
  final String unidadAcuicolaId;
  final String? estanqueId;
  final String? clienteId;
  final String clienteNombre;
  final String? clienteCedulaNit;
  final String loteId;
  final String codigoLote;
  final String estanqueNombre;
  final String especie;
  final SalePresentation tipoVenta;
  final int cantidadPeces;
  final double pesoVivoKg;
  final double pesoArregladoKg;
  final double mermaKg;
  final double mermaPct;
  final double mermaGPpe; // merma en gramos por pez
  final String baseCobro; // 'peso_vivo' | 'peso_arreglado'
  final double biomasaVendidaKg; // Biomasa cosechada de la piscina (peso vivo)
  final double precioUnitarioKg;
  final double ingresoBruto;
  final double cogs; // Costo de producción cargado al lote
  final double utilidadNeta;
  final String estadoPago; // 'Pendiente' | 'Pagado'
  final String metodoPago; // 'Efectivo' | 'Transferencia' | 'Credito'
  final DateTime? fechaVencimientoPago;
  final DateTime? fechaCobro;
  final bool esCosechaTotal;
  final bool anulada;
  final String? motivoAnulacion;
  final DateTime? anuladaEn;
  final double? pesoPromedioG;
  final double? porcentajeViscerasPct;
  final DateTime creadoEn;

  const BatchSale({
    required this.id,
    required this.empresaId,
    required this.unidadAcuicolaId,
    this.estanqueId,
    this.clienteId,
    required this.clienteNombre,
    this.clienteCedulaNit,
    required this.loteId,
    required this.codigoLote,
    required this.estanqueNombre,
    required this.especie,
    this.tipoVenta = SalePresentation.vivo,
    this.cantidadPeces = 0,
    this.pesoVivoKg = 0.0,
    this.pesoArregladoKg = 0.0,
    this.mermaKg = 0.0,
    this.mermaPct = 0.0,
    this.mermaGPpe = 0.0,
    this.baseCobro = 'peso_vivo',
    required this.biomasaVendidaKg,
    required this.precioUnitarioKg,
    required this.ingresoBruto,
    required this.cogs,
    required this.utilidadNeta,
    this.estadoPago = 'Pagado',
    this.metodoPago = 'Efectivo',
    this.fechaVencimientoPago,
    this.fechaCobro,
    this.esCosechaTotal = false,
    this.anulada = false,
    this.motivoAnulacion,
    this.anuladaEn,
    this.pesoPromedioG,
    this.porcentajeViscerasPct,
    required this.creadoEn,
  });

  /// Margen neto de ganancia porcentual
  double get margenNetoPct =>
      ingresoBruto > 0 ? (utilidadNeta / ingresoBruto) * 100.0 : 0.0;

  /// Peso vivo efectivo cosechado de la piscina
  double get effectivePesoVivoKg =>
      pesoVivoKg > 0 ? pesoVivoKg : biomasaVendidaKg;

  /// Peso arreglado efectivo entregado al comprador
  double get effectivePesoArregladoKg =>
      pesoArregladoKg > 0 ? pesoArregladoKg : effectivePesoVivoKg;

  /// Indica si la venta ya fue recaudada en caja/bancos
  bool get isPagado => !anulada && estadoPago.toLowerCase().trim() == 'pagado';

  /// Indica si la venta se encuentra en cartera pendiente de cobro
  bool get isPendienteCobro => !anulada && !isPagado;

  /// Indica si el plazo de crédito ya venció frente a la fecha actual
  bool get isCreditoVencido {
    if (!isPendienteCobro || fechaVencimientoPago == null) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(
      fechaVencimientoPago!.year,
      fechaVencimientoPago!.month,
      fechaVencimientoPago!.day,
    );
    return due.isBefore(today);
  }

  static double _parseDouble(Object? raw, [double fallback = 0.0]) {
    if (raw == null) return fallback;
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw.toString().trim()) ?? fallback;
  }

  static int _parseInt(Object? raw, [int fallback = 0]) {
    if (raw == null) return fallback;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse(raw.toString().trim()) ?? fallback;
  }

  static DateTime? _parseDateOrNull(Object? raw) {
    if (raw == null) return null;
    final str = raw.toString().trim();
    if (str.isEmpty) return null;
    return DateTime.tryParse(str);
  }

  BatchSale copyWith({
    String? id,
    String? empresaId,
    String? unidadAcuicolaId,
    String? estanqueId,
    String? clienteId,
    String? clienteNombre,
    String? clienteCedulaNit,
    String? loteId,
    String? codigoLote,
    String? estanqueNombre,
    String? especie,
    SalePresentation? tipoVenta,
    int? cantidadPeces,
    double? pesoVivoKg,
    double? pesoArregladoKg,
    double? mermaKg,
    double? mermaPct,
    double? mermaGPpe,
    String? baseCobro,
    double? biomasaVendidaKg,
    double? precioUnitarioKg,
    double? ingresoBruto,
    double? cogs,
    double? utilidadNeta,
    String? estadoPago,
    String? metodoPago,
    DateTime? fechaVencimientoPago,
    DateTime? fechaCobro,
    bool? esCosechaTotal,
    bool? anulada,
    String? motivoAnulacion,
    DateTime? anuladaEn,
    double? pesoPromedioG,
    double? porcentajeViscerasPct,
    DateTime? creadoEn,
  }) {
    return BatchSale(
      id: id ?? this.id,
      empresaId: empresaId ?? this.empresaId,
      unidadAcuicolaId: unidadAcuicolaId ?? this.unidadAcuicolaId,
      estanqueId: estanqueId ?? this.estanqueId,
      clienteId: clienteId ?? this.clienteId,
      clienteNombre: clienteNombre ?? this.clienteNombre,
      clienteCedulaNit: clienteCedulaNit ?? this.clienteCedulaNit,
      loteId: loteId ?? this.loteId,
      codigoLote: codigoLote ?? this.codigoLote,
      estanqueNombre: estanqueNombre ?? this.estanqueNombre,
      especie: especie ?? this.especie,
      tipoVenta: tipoVenta ?? this.tipoVenta,
      cantidadPeces: cantidadPeces ?? this.cantidadPeces,
      pesoVivoKg: pesoVivoKg ?? this.pesoVivoKg,
      pesoArregladoKg: pesoArregladoKg ?? this.pesoArregladoKg,
      mermaKg: mermaKg ?? this.mermaKg,
      mermaPct: mermaPct ?? this.mermaPct,
      mermaGPpe: mermaGPpe ?? this.mermaGPpe,
      baseCobro: baseCobro ?? this.baseCobro,
      biomasaVendidaKg: biomasaVendidaKg ?? this.biomasaVendidaKg,
      precioUnitarioKg: precioUnitarioKg ?? this.precioUnitarioKg,
      ingresoBruto: ingresoBruto ?? this.ingresoBruto,
      cogs: cogs ?? this.cogs,
      utilidadNeta: utilidadNeta ?? this.utilidadNeta,
      estadoPago: estadoPago ?? this.estadoPago,
      metodoPago: metodoPago ?? this.metodoPago,
      fechaVencimientoPago: fechaVencimientoPago ?? this.fechaVencimientoPago,
      fechaCobro: fechaCobro ?? this.fechaCobro,
      esCosechaTotal: esCosechaTotal ?? this.esCosechaTotal,
      anulada: anulada ?? this.anulada,
      motivoAnulacion: motivoAnulacion ?? this.motivoAnulacion,
      anuladaEn: anuladaEn ?? this.anuladaEn,
      pesoPromedioG: pesoPromedioG ?? this.pesoPromedioG,
      porcentajeViscerasPct:
          porcentajeViscerasPct ?? this.porcentajeViscerasPct,
      creadoEn: creadoEn ?? this.creadoEn,
    );
  }

  factory BatchSale.fromJson(Map<String, dynamic> json) {
    final double rawBiomasa = json['biomasa_vendida_kg'] != null
        ? _parseDouble(json['biomasa_vendida_kg'])
        : _parseDouble(json['cantidad_kg']);
    final double rawVivo = json['peso_vivo_kg'] != null
        ? _parseDouble(json['peso_vivo_kg'])
        : rawBiomasa;
    final double rawArreglado = json['peso_arreglado_kg'] != null
        ? _parseDouble(json['peso_arreglado_kg'])
        : rawVivo;
    final double rawMermaKg = json['merma_kg'] != null
        ? _parseDouble(json['merma_kg'])
        : (rawVivo - rawArreglado > 0 ? rawVivo - rawArreglado : 0.0);
    final double rawMermaPct = json['merma_pct'] != null
        ? _parseDouble(json['merma_pct'])
        : (json['porcentaje_visceras_pct'] != null
            ? _parseDouble(json['porcentaje_visceras_pct'])
            : (rawVivo > 0 ? (rawMermaKg / rawVivo) * 100.0 : 0.0));
    final int rawCantidadPeces = _parseInt(json['cantidad_peces']);
    final double rawMermaG = json['merma_g_por_pez'] != null
        ? _parseDouble(json['merma_g_por_pez'])
        : (rawCantidadPeces > 0
            ? (rawMermaKg * 1000.0) / rawCantidadPeces
            : 0.0);

    final estadoPago = json['estado_pago']?.toString() ?? 'Pagado';
    final defaultMetodo =
        estadoPago.toLowerCase() == 'pendiente' ? 'Credito' : 'Efectivo';

    return BatchSale(
      id: json['id']?.toString() ?? '',
      empresaId: json['empresa_id']?.toString() ?? '',
      unidadAcuicolaId:
          (json['unidad_acuicola_id'] ?? json['unit_id'])?.toString() ?? '',
      estanqueId: json['estanque_id']?.toString(),
      clienteId: json['cliente_id']?.toString(),
      clienteNombre:
          json['cliente_nombre']?.toString() ?? 'Cliente Mostrador',
      clienteCedulaNit: json['cliente_cedula_nit']?.toString(),
      loteId: json['lote_id']?.toString() ?? '',
      codigoLote: json['codigo_lote']?.toString() ?? '',
      estanqueNombre: json['estanque_nombre']?.toString() ?? '',
      especie:
          (json['especie'] ?? json['species_name'])?.toString() ?? '',
      tipoVenta: SalePresentation.fromString(json['tipo_venta']?.toString()),
      cantidadPeces: rawCantidadPeces,
      pesoVivoKg: rawVivo,
      pesoArregladoKg: rawArreglado,
      mermaKg: rawMermaKg,
      mermaPct: rawMermaPct,
      mermaGPpe: rawMermaG,
      baseCobro: json['base_cobro']?.toString() ?? 'peso_vivo',
      biomasaVendidaKg: rawBiomasa > 0 ? rawBiomasa : rawVivo,
      precioUnitarioKg: json['precio_unitario_kg'] != null
          ? _parseDouble(json['precio_unitario_kg'])
          : _parseDouble(json['precio_kg']),
      ingresoBruto: json['ingreso_bruto'] != null
          ? _parseDouble(json['ingreso_bruto'])
          : _parseDouble(json['total']),
      cogs: _parseDouble(json['cogs']),
      utilidadNeta: _parseDouble(json['utilidad_neta']),
      estadoPago: estadoPago,
      metodoPago: json['metodo_pago']?.toString() ?? defaultMetodo,
      fechaVencimientoPago: _parseDateOrNull(json['fecha_vencimiento_pago']),
      fechaCobro: _parseDateOrNull(json['fecha_cobro']),
      esCosechaTotal: json['es_cosecha_total'] == true,
      anulada: json['anulada'] == true,
      motivoAnulacion: json['motivo_anulacion']?.toString(),
      anuladaEn: _parseDateOrNull(json['anulada_en']),
      pesoPromedioG: json['peso_promedio_g'] != null
          ? _parseDouble(json['peso_promedio_g'])
          : (rawCantidadPeces > 0 && rawVivo > 0
              ? (rawVivo * 1000.0) / rawCantidadPeces
              : null),
      porcentajeViscerasPct: rawMermaPct,
      creadoEn: _parseDateOrNull(json['creado_en']) ??
          _parseDateOrNull(json['fecha']) ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'empresa_id': empresaId,
        'unidad_acuicola_id': unidadAcuicolaId,
        if (estanqueId != null && estanqueId!.isNotEmpty)
          'estanque_id': estanqueId,
        if (clienteId != null && clienteId!.isNotEmpty) 'cliente_id': clienteId,
        'cliente_nombre': clienteNombre,
        if (clienteCedulaNit != null && clienteCedulaNit!.trim().isNotEmpty)
          'cliente_cedula_nit': clienteCedulaNit!.trim(),
        'lote_id': loteId,
        'codigo_lote': codigoLote,
        'estanque_nombre': estanqueNombre,
        'especie': especie,
        'tipo_venta': tipoVenta.toDbString(),
        'cantidad_peces': cantidadPeces,
        'peso_vivo_kg': effectivePesoVivoKg,
        'peso_arreglado_kg': effectivePesoArregladoKg,
        'merma_kg': mermaKg,
        'merma_pct': mermaPct,
        'merma_g_por_pez': mermaGPpe,
        'base_cobro': baseCobro,
        'biomasa_vendida_kg': biomasaVendidaKg,
        'precio_unitario_kg': precioUnitarioKg,
        'ingreso_bruto': ingresoBruto,
        'cogs': cogs,
        'utilidad_neta': utilidadNeta,
        'estado_pago': estadoPago,
        'metodo_pago': metodoPago,
        if (fechaVencimientoPago != null)
          'fecha_vencimiento_pago':
              fechaVencimientoPago!.toIso8601String().split('T').first,
        if (fechaCobro != null) 'fecha_cobro': fechaCobro!.toIso8601String(),
        'es_cosecha_total': esCosechaTotal,
        'anulada': anulada,
        if (motivoAnulacion != null && motivoAnulacion!.trim().isNotEmpty)
          'motivo_anulacion': motivoAnulacion!.trim(),
        if (anuladaEn != null) 'anulada_en': anuladaEn!.toIso8601String(),
        'peso_promedio_g': pesoPromedioG,
        'porcentaje_visceras_pct': porcentajeViscerasPct ?? mermaPct,
        'creado_en': creadoEn.toIso8601String(),
      };
}
