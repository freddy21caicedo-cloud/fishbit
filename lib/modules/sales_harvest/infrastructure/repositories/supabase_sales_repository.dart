import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fishbit_finance/core/errors/app_failure.dart';
import 'package:fishbit_finance/core/events/app_event_bus.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/models/batch_sale.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/models/client.dart';
import 'package:fishbit_finance/modules/sales_harvest/domain/repositories/sales_repository.dart';

class SupabaseSalesRepository implements SalesRepository {
  final SupabaseClient _supabase;
  final AppEventBus _eventBus;

  SupabaseSalesRepository(this._supabase, this._eventBus);

  static final List<Client> _demoClients = [
    Client(
      id: 'cl100000-0000-0000-0000-000000000001',
      empresaId: 'c1000000-0000-0000-0000-000000000001',
      nombre: 'Distribuidora del Mar S.A.S.',
      cedulaNit: '900.123.456-7',
      telefono: '+57 312 456 7890',
      email: 'compras@distrimar.com',
      creadoEn: DateTime.now().subtract(const Duration(days: 30)),
    ),
    Client(
      id: 'cl100000-0000-0000-0000-000000000002',
      empresaId: 'c1000000-0000-0000-0000-000000000001',
      nombre: 'Restaurante Pescadería Central',
      cedulaNit: '800.987.654-1',
      telefono: '+57 301 987 6543',
      email: 'pedidos@pescaderia.com',
      creadoEn: DateTime.now().subtract(const Duration(days: 15)),
    ),
  ];

  static final List<BatchSale> _demoSales = [
    BatchSale(
      id: 's1000000-0000-0000-0000-000000000001',
      empresaId: 'c1000000-0000-0000-0000-000000000001',
      unidadAcuicolaId: 'u1000000-0000-0000-0000-000000000001',
      estanqueId: 'p1000000-0000-0000-0000-000000000001',
      loteId: 'b1000000-0000-0000-0000-000000000001',
      codigoLote: 'LOT-TIL-01-2026',
      estanqueNombre: 'Estanque 01 (Geomembrana)',
      clienteId: 'cl100000-0000-0000-0000-000000000001',
      clienteNombre: 'Distribuidora del Mar S.A.S.',
      clienteCedulaNit: '900.123.456-7',
      especie: 'Tilapia Roja',
      tipoVenta: SalePresentation.evisceradoCompleto,
      cantidadPeces: 1700,
      pesoVivoKg: 850.0,
      pesoArregladoKg: 710.0,
      mermaKg: 140.0,
      mermaPct: 16.47,
      mermaGPpe: 82.35,
      baseCobro: 'peso_vivo',
      biomasaVendidaKg: 850.0,
      precioUnitarioKg: 9200.0,
      ingresoBruto: 7820000.0,
      cogs: 3713684.0,
      utilidadNeta: 4106316.0,
      estadoPago: 'Pagado',
      metodoPago: 'Transferencia',
      pesoPromedioG: 500.0,
      porcentajeViscerasPct: 16.47,
      creadoEn: DateTime.now().subtract(const Duration(days: 2)),
    ),
  ];

  bool _isMissingColumnError(Object error) {
    if (error is PostgrestException) {
      return error.code == 'PGRST204' || error.code == '42703';
    }
    final msg = error.toString();
    return msg.contains('PGRST204') || msg.contains('42703');
  }

  Map<String, dynamic> _buildLegacyCompatibleSalePayload(BatchSale sale) {
    return <String, dynamic>{
      'id': sale.id,
      'empresa_id': sale.empresaId,
      'unidad_acuicola_id': sale.unidadAcuicolaId,
      if (sale.clienteId != null && sale.clienteId!.isNotEmpty)
        'cliente_id': sale.clienteId,
      'cliente_nombre': sale.clienteNombre,
      'lote_id': sale.loteId,
      'codigo_lote': sale.codigoLote,
      'estanque_nombre': sale.estanqueNombre,
      'especie': sale.especie,
      'biomasa_vendida_kg': sale.effectivePesoVivoKg,
      'precio_unitario_kg': sale.precioUnitarioKg,
      'ingreso_bruto': sale.ingresoBruto,
      'cogs': sale.cogs,
      'utilidad_neta': sale.utilidadNeta,
      'estado_pago': sale.estadoPago,
      'peso_promedio_g': sale.pesoPromedioG,
      'porcentaje_visceras_pct': sale.porcentajeViscerasPct ?? sale.mermaPct,
      'creado_en': sale.creadoEn.toIso8601String(),
    };
  }

  @override
  Future<List<BatchSale>> fetchSales(
    String empresaId,
    String unidadAcuicolaId,
  ) async {
    if (empresaId.startsWith('c1000000-')) {
      return List<BatchSale>.unmodifiable(_demoSales);
    }
    try {
      var query = _supabase
          .from('ventas_lotes')
          .select('*')
          .eq('empresa_id', empresaId);

      if (unidadAcuicolaId.isNotEmpty && unidadAcuicolaId != empresaId) {
        query = query.eq('unidad_acuicola_id', unidadAcuicolaId);
      }

      final res = await query.order('creado_en', ascending: false).limit(150);
      return (res as List)
          .map((row) => BatchSale.fromJson(row as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('[SalesRepository] Error al consultar ventas_lotes: $e');
      return const [];
    }
  }

  @override
  Future<BatchSale> recordSale(BatchSale sale) async {
    if (sale.empresaId.startsWith('c1000000-')) {
      _demoSales.insert(0, sale);
      _fireRecordedEvent(sale);
      return sale;
    }

    try {
      Map<String, dynamic> inserted;
      try {
        inserted = await _supabase
            .from('ventas_lotes')
            .insert(sale.toJson())
            .select()
            .single();
      } catch (innerError) {
        if (_isMissingColumnError(innerError)) {
          inserted = await _supabase
              .from('ventas_lotes')
              .insert(_buildLegacyCompatibleSalePayload(sale))
              .select()
              .single();
        } else {
          rethrow;
        }
      }

      final persisted = BatchSale.fromJson({
        ...sale.toJson(),
        ...inserted,
      });

      _fireRecordedEvent(persisted);
      return persisted;
    } catch (e) {
      debugPrint('[SalesRepository] Error al registrar venta en Supabase: $e');
      if (e is AppFailure) rethrow;
      throw ServerFailure('No se pudo guardar el despacho en el servidor: $e');
    }
  }

  void _fireRecordedEvent(BatchSale sale) {
    _eventBus.fire(
      HarvestSaleRecordedEvent(
        loteId: sale.loteId,
        estanqueId: sale.estanqueId,
        biomasaVendidaKg: sale.effectivePesoVivoKg,
        ingresoBruto: sale.ingresoBruto,
        cogs: sale.cogs,
        pecesVendidos: sale.cantidadPeces,
      ),
    );
  }

  @override
  Future<BatchSale> markSaleAsPaid(
    BatchSale sale, {
    required String metodoPago,
  }) async {
    final now = DateTime.now();
    final updated = sale.copyWith(
      estadoPago: 'Pagado',
      metodoPago: metodoPago,
      fechaCobro: now,
    );

    if (sale.empresaId.startsWith('c1000000-')) {
      final idx = _demoSales.indexWhere((s) => s.id == sale.id);
      if (idx != -1) _demoSales[idx] = updated;
      return updated;
    }

    try {
      try {
        await _supabase
            .from('ventas_lotes')
            .update({
              'estado_pago': 'Pagado',
              'metodo_pago': metodoPago,
              'fecha_cobro': now.toIso8601String(),
            })
            .eq('id', sale.id)
            .eq('empresa_id', sale.empresaId);
      } catch (innerError) {
        if (_isMissingColumnError(innerError)) {
          await _supabase
              .from('ventas_lotes')
              .update({'estado_pago': 'Pagado'})
              .eq('id', sale.id)
              .eq('empresa_id', sale.empresaId);
        } else {
          rethrow;
        }
      }
      return updated;
    } catch (e) {
      debugPrint('[SalesRepository] Error al registrar cobro de venta: $e');
      throw ServerFailure('No se pudo actualizar el estado de pago: $e');
    }
  }

  @override
  Future<BatchSale> cancelSale(
    BatchSale sale, {
    required String motivo,
  }) async {
    final now = DateTime.now();
    final cancelled = sale.copyWith(
      anulada: true,
      motivoAnulacion: motivo.trim().isEmpty
          ? 'Corrección operativa en FishSales'
          : motivo.trim(),
      anuladaEn: now,
    );

    if (sale.empresaId.startsWith('c1000000-')) {
      final idx = _demoSales.indexWhere((s) => s.id == sale.id);
      if (idx != -1) _demoSales[idx] = cancelled;
      _fireCancelledEvent(sale);
      return cancelled;
    }

    try {
      try {
        await _supabase
            .from('ventas_lotes')
            .update({
              'anulada': true,
              'motivo_anulacion': cancelled.motivoAnulacion,
              'anulada_en': now.toIso8601String(),
            })
            .eq('id', sale.id)
            .eq('empresa_id', sale.empresaId);
      } catch (innerError) {
        if (_isMissingColumnError(innerError)) {
          await _supabase
              .from('ventas_lotes')
              .delete()
              .eq('id', sale.id)
              .eq('empresa_id', sale.empresaId);
        } else {
          rethrow;
        }
      }

      _fireCancelledEvent(sale);
      return cancelled;
    } catch (e) {
      debugPrint('[SalesRepository] Error al anular venta: $e');
      throw ServerFailure('No se pudo anular el despacho: $e');
    }
  }

  void _fireCancelledEvent(BatchSale sale) {
    _eventBus.fire(
      HarvestSaleCancelledEvent(
        loteId: sale.loteId,
        estanqueId: sale.estanqueId,
        biomasaRestauradaKg: sale.effectivePesoVivoKg,
        pecesRestaurados: sale.cantidadPeces,
        cogsRestaurado: sale.cogs,
      ),
    );
  }

  @override
  Future<List<Client>> fetchClients(String empresaId) async {
    if (empresaId.startsWith('c1000000-')) {
      return List<Client>.unmodifiable(_demoClients);
    }
    try {
      final res = await _supabase
          .from('clientes')
          .select('*')
          .eq('empresa_id', empresaId)
          .order('creado_en', ascending: true)
          .limit(150);

      return (res as List)
          .map((row) => Client.fromJson(row as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('[SalesRepository] Error al obtener clientes: $e');
      return const [];
    }
  }

  @override
  Future<Client> createClient(Client client) async {
    if (client.empresaId.startsWith('c1000000-')) {
      _demoClients.add(client);
      return client;
    }
    try {
      Map<String, dynamic> res;
      try {
        res = await _supabase
            .from('clientes')
            .insert(client.toJson())
            .select()
            .single();
      } catch (innerError) {
        if (_isMissingColumnError(innerError)) {
          res = await _supabase
              .from('clientes')
              .insert({
                'id': client.id,
                'empresa_id': client.empresaId,
                'nombre': client.nombre.trim(),
                if (client.telefono != null && client.telefono!.isNotEmpty)
                  'telefono': client.telefono,
                if (client.email != null && client.email!.isNotEmpty)
                  'email': client.email,
              })
              .select()
              .single();
        } else {
          rethrow;
        }
      }

      return Client.fromJson({
        ...client.toJson(),
        ...res,
      });
    } catch (e) {
      debugPrint('[SalesRepository] Error al crear cliente en BD: $e');
      rethrow;
    }
  }
}
