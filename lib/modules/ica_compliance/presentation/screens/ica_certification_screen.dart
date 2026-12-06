import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fishbit_finance/core/design_system/app_colors.dart';
import 'package:fishbit_finance/core/design_system/app_typography.dart';
import 'package:fishbit_finance/core/design_system/fade_content.dart';
import 'package:fishbit_finance/core/design_system/fishbit_header.dart';
import 'package:fishbit_finance/core/design_system/floating_dock_layout.dart';
import 'package:fishbit_finance/core/design_system/glass_badge.dart';
import 'package:fishbit_finance/core/design_system/glass_card.dart';
import 'package:fishbit_finance/core/design_system/glass_container.dart';
import 'package:fishbit_finance/core/design_system/hero_tabs.dart';
import 'package:fishbit_finance/core/design_system/vertical_speed_dial.dart';
import 'package:fishbit_finance/core/reports/ica_official_reports_engine.dart';
import 'package:fishbit_finance/core/utils/currency_formatters.dart';
import 'package:fishbit_finance/modules/feeding_nutrition/presentation/providers/nutrition_provider.dart';
import 'package:fishbit_finance/modules/ica_compliance/domain/models/ica_personal_record.dart';
import 'package:fishbit_finance/modules/ica_compliance/domain/models/ica_vehiculo_record.dart';
import 'package:fishbit_finance/modules/ica_compliance/domain/services/semester_balance_calculator.dart';
import 'package:fishbit_finance/modules/ica_compliance/presentation/providers/ica_compliance_provider.dart';
import 'package:fishbit_finance/modules/ica_compliance/presentation/screens/ica_biosecurity_wizards.dart';
import 'package:fishbit_finance/modules/ponds_batches/presentation/providers/ponds_provider.dart';
import 'package:fishbit_finance/modules/sales_harvest/presentation/providers/sales_provider.dart';
import 'package:fishbit_finance/modules/water_quality/presentation/providers/water_quality_provider.dart';

enum _FiltroRegistroSanitario { todos, personal, vehiculos, necropsias, limpieza }

class IcaCertificationScreen extends ConsumerStatefulWidget {
  const IcaCertificationScreen({super.key});

  @override
  ConsumerState<IcaCertificationScreen> createState() => _IcaCertificationScreenState();
}

class _IcaCertificationScreenState extends ConsumerState<IcaCertificationScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  _FiltroRegistroSanitario _filtroSanitario = _FiltroRegistroSanitario.todos;
  late int _semestreSeleccionado;
  late int _anioSeleccionado;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _semestreSeleccionado = now.month <= 6 ? 1 : 2;
    _anioSeleccionado = now.year;
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final engine = ref.watch(icaReportsEngineProvider);
    final pondsState = ref.watch(pondsProvider);
    final nutritionState = ref.watch(nutritionProvider);
    final waterState = ref.watch(waterQualityProvider);
    final salesState = ref.watch(salesProvider);
    final icaState = ref.watch(icaComplianceProvider);

    final isRegistrosTab = _tabController.index == 0;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              FishBitHeader(
                onRefresh: () {
                  ref.read(waterQualityProvider.notifier).loadParameters();
                  ref.read(nutritionProvider.notifier).loadData();
                  ref.read(pondsProvider.notifier).loadPondsAndBatches();
                  ref.read(icaComplianceProvider.notifier).loadAllRecords();
                },
              ),
              SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1080),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FadeContent(
                            delay: Duration.zero,
                            child: _buildModuleTitle(context, isDark),
                          ),
                          const SizedBox(height: 14),
                          FadeContent(
                            delay: const Duration(milliseconds: 70),
                            child: Center(
                              child: HeroTabsBar(
                                controller: _tabController,
                                borderless: true,
                                onTap: (_) => setState(() {}),
                                tabs: [
                                  HeroTabItem(
                                    key: const Key('tab_ica_registros'),
                                    label: 'Registros sanitarios',
                                    icon: Icons.health_and_safety_rounded,
                                    accentColor: AppColors.cyanWater,
                                    badgeCount: icaState.totalSanitaryRecords,
                                  ),
                                  const HeroTabItem(
                                    key: Key('tab_ica_reportes'),
                                    label: 'Generador de Reportes',
                                    icon: Icons.table_view_rounded,
                                    accentColor: AppColors.greenBiomass,
                                  ),
                                  const HeroTabItem(
                                    key: Key('tab_ica_inventario'),
                                    label: 'Inventario Semestral',
                                    icon: Icons.inventory_2_rounded,
                                    accentColor: AppColors.amberWarning,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1080),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: AnimatedBuilder(
                        animation: _tabController,
                        builder: (context, _) {
                          final Widget tabContent = switch (_tabController.index) {
                            0 => _buildRegistrosSanitariosTab(context, icaState, isDark),
                            1 => _buildGeneradorReportesTab(
                                context,
                                engine,
                                pondsState,
                                nutritionState,
                                waterState,
                                salesState,
                                icaState,
                                isDark,
                              ),
                            2 => _buildInventarioSemestralTab(
                                context,
                                engine,
                                pondsState,
                                salesState,
                                isDark,
                              ),
                            _ => const SizedBox.shrink(),
                          };

                          return FadeContent(
                            key: ValueKey<int>(_tabController.index),
                            delay: Duration.zero,
                            duration: const Duration(milliseconds: 340),
                            offsetY: 10,
                            blurSigma: 4,
                            child: tabContent,
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
              SliverDockBottomSpacer(extra: isRegistrosTab ? 88.0 : 24.0),
            ],
          ),

          // Botón "+" desplegable exclusivo de "Registros sanitarios"
          if (isRegistrosTab)
            Positioned.fill(
              child: VerticalSpeedDial(
                toggleButtonKey: const Key('ica_speed_dial_toggle'),
                bottomOffset:
                    FloatingDockLayout.dockTopOffset(context) + FloatingDockLayout.fabDockGap,
                primaryColor: AppColors.cyanWater,
                hoverPrimaryColor: AppColors.greenBiomass,
                actions: [
                  VerticalSpeedDialAction(
                    key: const Key('dial_ica_f01'),
                    label: 'Ingreso de Personal (F-01)',
                    icon: Icons.badge_rounded,
                    hoverIconColor: AppColors.cyanWater,
                    onTap: () => IngresoPersonalWizardScreen.open(context),
                  ),
                  VerticalSpeedDialAction(
                    key: const Key('dial_ica_f02'),
                    label: 'Desinfección Vehículo (F-02)',
                    icon: Icons.local_shipping_rounded,
                    hoverIconColor: AppColors.amberWarning,
                    onTap: () => IngresoVehiculoWizardScreen.open(context),
                  ),
                  VerticalSpeedDialAction(
                    key: const Key('dial_ica_f03'),
                    label: 'Necropsia Clínica (F-03)',
                    icon: Icons.biotech_rounded,
                    hoverIconColor: AppColors.purpleAnalytics,
                    onTap: () => NecropsiaWizardScreen.open(context),
                  ),
                  VerticalSpeedDialAction(
                    key: const Key('dial_ica_f06'),
                    label: 'Limpieza de Áreas (F-06)',
                    icon: Icons.cleaning_services_rounded,
                    hoverIconColor: AppColors.greenBiomass,
                    onTap: () => LimpiezaDesinfeccionWizardScreen.open(context),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ===========================================================================
  // ENCABEZADO DEL MÓDULO: FishBit Certificación • Establecimiento Acuícola Bioseguro
  // ===========================================================================
  Widget _buildModuleTitle(BuildContext context, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'Fish',
                style: AppTypography.displayLarge.copyWith(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.7,
                  color: AppColors.cyanWater,
                  shadows: [
                    Shadow(
                      color: AppColors.cyanWater.withValues(alpha: 0.45),
                      blurRadius: 12,
                    ),
                  ],
                ),
              ),
              TextSpan(
                text: 'Bit',
                style: AppTypography.displayLarge.copyWith(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.7,
                  color: AppColors.coralAction,
                  shadows: [
                    Shadow(
                      color: AppColors.coralAction.withValues(alpha: 0.45),
                      blurRadius: 12,
                    ),
                  ],
                ),
              ),
              TextSpan(
                text: ' Certificación',
                style: AppTypography.displayLarge.copyWith(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.7,
                  color: isDark ? Colors.white : AppColors.textPrimaryLight,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 5),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 32,
              height: 3,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                gradient: const LinearGradient(
                  colors: [AppColors.cyanWater, AppColors.greenBiomass],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Establecimiento Acuícola Bioseguro',
                style: AppTypography.titleSmall.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.accentText(context, AppColors.greenBiomass),
                  letterSpacing: 0.1,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ===========================================================================
  // PESTAÑA 1: REGISTROS SANITARIOS (SOLO REGISTROS DILIGENCIABLES EN ESTE MÓDULO)
  // ===========================================================================
  Widget _buildRegistrosSanitariosTab(
    BuildContext context,
    IcaComplianceState icaState,
    bool isDark,
  ) {
    final entries = <_SanitaryTimelineItem>[
      for (final p in icaState.personalRecords)
        _SanitaryTimelineItem(
          id: p.id,
          codigo: 'F-01',
          tipo: _FiltroRegistroSanitario.personal,
          titulo: p.nombreCompleto,
          subtitulo: '${p.tipoPersona.label} • ${p.motivoVisita}',
          etiquetas: [
            if (p.desinfeccionCalzado) 'Pediluvio OK',
            if (p.lavadoManos) 'Manos OK',
            p.haVisitadoOtrasGranjas ? 'Alerta 72h' : '72h Libre',
          ],
          alerta: p.haVisitadoOtrasGranjas || p.presentaSintomas,
          fecha: p.fecha,
          hora: p.horaIngreso,
          createdAt: p.createdAt,
          icono: Icons.badge_rounded,
          color: AppColors.cyanWater,
          detalles: {
            'Formato ICA': 'F-01 Ingreso de Personal y Visitantes',
            'Nombre completo': p.nombreCompleto,
            'Documento': p.documentoIdentidad,
            if (p.telefono != null && p.telefono!.isNotEmpty) 'Teléfono': p.telefono!,
            'Perfil': p.tipoPersona.label,
            if (p.entidadProcedencia != null && p.entidadProcedencia!.isNotEmpty)
              'Entidad / Origen': p.entidadProcedencia!,
            'Motivo visita': p.motivoVisita,
            'Horario': '${p.horaIngreso}${p.horaSalida != null ? " – ${p.horaSalida}" : ""}',
            'Visitó granjas 72h': p.haVisitadoOtrasGranjas
                ? 'SÍ (${p.detalleOtrasGranjas ?? "Sin detalle"})'
                : 'NO',
            'Protocolo acceso': [
              if (p.lavadoManos) 'Lavado de manos',
              if (p.desinfeccionCalzado) 'Pediluvio calzado',
              if (p.indumentariaLimpia) 'Dotación limpia',
            ].join(' • '),
            'Autorizó': p.autorizaIngreso ?? 'Director Técnico',
          },
        ),
      for (final v in icaState.vehiculoRecords)
        _SanitaryTimelineItem(
          id: v.id,
          codigo: 'F-02',
          tipo: _FiltroRegistroSanitario.vehiculos,
          titulo: 'Placa ${v.placa} • ${v.conductor}',
          subtitulo: '${v.tipoVehiculo.label} • Origen: ${v.procedencia}',
          etiquetas: [
            if (v.desinfeccionRodiluvio) 'Rodiluvio',
            if (v.desinfeccionArcoAspersion) 'Aspersión',
            v.concentracionPpm,
          ],
          alerta: !v.desinfeccionRodiluvio && !v.desinfeccionArcoAspersion,
          fecha: v.fecha,
          hora: v.horaIngreso,
          createdAt: v.createdAt,
          icono: Icons.local_shipping_rounded,
          color: AppColors.amberWarning,
          detalles: {
            'Formato ICA': 'F-02 Ingreso y Desinfección de Vehículos',
            'Placa': v.placa,
            'Tipo de vehículo': v.tipoVehiculo.label,
            'Conductor': v.conductor,
            if (v.documentoConductor != null && v.documentoConductor!.isNotEmpty)
              'Documento': v.documentoConductor!,
            'Procedencia': v.procedencia,
            'Destino interno': v.destinoInterno,
            'Desinfectante': '${v.desinfectanteUtilizado} (${v.concentracionPpm})',
            'Tiempo contacto': '${v.tiempoContactoMinutos} min',
            'Barreras aplicadas': [
              if (v.desinfeccionRodiluvio) 'Rodiluvio',
              if (v.desinfeccionArcoAspersion) 'Arco de aspersión',
            ].join(' + '),
            'Responsable': v.responsableDesinfeccion ?? 'Operario Control Acceso',
          },
        ),
      for (final n in icaState.necropsiaRecords)
        _SanitaryTimelineItem(
          id: n.id,
          codigo: 'F-03',
          tipo: _FiltroRegistroSanitario.necropsias,
          titulo: '${n.estanqueNombre ?? "Muestreo Sanitario"} • ${n.especie}',
          subtitulo: n.diagnosticoPresuntivo,
          etiquetas: [
            '${n.numeroEjemplares} peces (${n.pesoPromedioGramos.toStringAsFixed(0)} g)',
            if (n.envioMuestrasLaboratorio) 'Muestra Lab',
            n.profesionalResponsable,
          ],
          alerta: n.presenciaEctoparasitos || n.envioMuestrasLaboratorio,
          fecha: n.fecha,
          hora: '',
          createdAt: n.createdAt,
          icono: Icons.biotech_rounded,
          color: AppColors.purpleAnalytics,
          detalles: {
            'Formato ICA': 'F-03 Registro de Necropsias y Hallazgos',
            'Estanque / Lote': '${n.estanqueNombre ?? "-"} ${n.loteCodigo != null ? "(${n.loteCodigo})" : ""}',
            'Especie y muestra': '${n.especie} • ${n.numeroEjemplares} ejemplares (${n.pesoPromedioGramos.toStringAsFixed(1)} g)',
            'Branquias': n.hallazgosBranquias,
            'Piel y aletas': n.hallazgosPielAletas,
            'Hígado / Bazo': '${n.hallazgosHigado} | ${n.hallazgosBazo}',
            'Diagnóstico': n.diagnosticoPresuntivo,
            'Conducta': n.conductaTratamiento,
            'Profesional': '${n.profesionalResponsable}${n.tarjetaProfesional != null ? " (${n.tarjetaProfesional})" : ""}',
          },
        ),
      for (final l in icaState.limpiezaRecords)
        _SanitaryTimelineItem(
          id: l.id,
          codigo: 'F-06',
          tipo: _FiltroRegistroSanitario.limpieza,
          titulo: l.areaEspecifica,
          subtitulo: '${l.procedimientoRealizado} • ${l.desinfectanteUtilizado}',
          etiquetas: [
            l.concentracionDosis,
            l.frecuencia,
            l.responsable,
          ],
          alerta: !l.verificacionVisual,
          fecha: l.fecha,
          hora: l.hora,
          createdAt: l.createdAt,
          icono: Icons.cleaning_services_rounded,
          color: AppColors.greenBiomass,
          detalles: {
            'Formato ICA': 'F-06 Limpieza y Desinfección de Áreas y Equipos',
            'Área / Equipo': l.areaEspecifica,
            'Frecuencia': l.frecuencia,
            'Procedimiento': l.procedimientoRealizado,
            'Desinfectante': '${l.desinfectanteUtilizado} (${l.concentracionDosis})',
            'Tiempo contacto': '${l.tiempoContactoMinutos} minutos',
            'Verificación': l.verificacionVisual ? 'Conforme' : 'Pendiente revisión',
            'Responsable': l.responsable,
            if (l.observaciones != null && l.observaciones!.isNotEmpty)
              'Observaciones': l.observaciones!,
          },
        ),
    ]..sort((a, b) {
        final cmpDate = b.fecha.compareTo(a.fecha);
        if (cmpDate != 0) return cmpDate;
        return b.createdAt.compareTo(a.createdAt);
      });

    final filtered = _filtroSanitario == _FiltroRegistroSanitario.todos
        ? entries
        : entries.where((e) => e.tipo == _filtroSanitario).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        // Píldoras de filtro por tipo de registro sanitario diligenciable
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _buildSanitaryFilterPill(
                context: context,
                isDark: isDark,
                filtro: _FiltroRegistroSanitario.todos,
                label: 'Todos',
                count: entries.length,
                color: AppColors.cyanWater,
              ),
              const SizedBox(width: 8),
              _buildSanitaryFilterPill(
                context: context,
                isDark: isDark,
                filtro: _FiltroRegistroSanitario.personal,
                label: 'Personal F-01',
                count: icaState.personalRecords.length,
                color: AppColors.cyanWater,
              ),
              const SizedBox(width: 8),
              _buildSanitaryFilterPill(
                context: context,
                isDark: isDark,
                filtro: _FiltroRegistroSanitario.vehiculos,
                label: 'Vehículos F-02',
                count: icaState.vehiculoRecords.length,
                color: AppColors.amberWarning,
              ),
              const SizedBox(width: 8),
              _buildSanitaryFilterPill(
                context: context,
                isDark: isDark,
                filtro: _FiltroRegistroSanitario.necropsias,
                label: 'Necropsias F-03',
                count: icaState.necropsiaRecords.length,
                color: AppColors.purpleAnalytics,
              ),
              const SizedBox(width: 8),
              _buildSanitaryFilterPill(
                context: context,
                isDark: isDark,
                filtro: _FiltroRegistroSanitario.limpieza,
                label: 'Limpieza F-06',
                count: icaState.limpiezaRecords.length,
                color: AppColors.greenBiomass,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        if (icaState.isLoading && entries.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (filtered.isEmpty)
          _buildEmptySanitaryState(context, isDark, isFiltered: entries.isNotEmpty)
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filtered.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final item = filtered[index];
              return _buildSanitaryRecordTile(context, item, isDark);
            },
          ),
      ],
    );
  }

  Widget _buildSanitaryFilterPill({
    required BuildContext context,
    required bool isDark,
    required _FiltroRegistroSanitario filtro,
    required String label,
    required int count,
    required Color color,
  }) {
    final selected = _filtroSanitario == filtro;
    final textColor = selected
        ? AppColors.accentText(context, color)
        : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight);

    return Semantics(
      button: true,
      selected: selected,
      label: '$label ($count)',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: () => setState(() => _filtroSanitario = filtro),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: selected
                  ? color.withValues(alpha: isDark ? 0.18 : 0.12)
                  : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white.withValues(alpha: 0.85)),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: selected
                    ? color.withValues(alpha: 0.55)
                    : (isDark ? Colors.white.withValues(alpha: 0.10) : AppColors.glassBorderLight),
                width: selected ? 1.3 : 1.0,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: textColor,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: selected
                        ? color.withValues(alpha: 0.22)
                        : (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05)),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: textColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptySanitaryState(BuildContext context, bool isDark, {required bool isFiltered}) {
    final quickFormatTags = <(String, String, IconData, Color)>[
      ('F-01', 'Ingreso de Personal', Icons.badge_rounded, AppColors.cyanWater),
      ('F-02', 'Desinfección Vehicular', Icons.local_shipping_rounded, AppColors.amberWarning),
      ('F-03', 'Necropsias Clínicas', Icons.biotech_rounded, AppColors.purpleAnalytics),
      ('F-06', 'Limpieza de Áreas', Icons.cleaning_services_rounded, AppColors.greenBiomass),
    ];

    return GlassContainer(
      borderRadius: 22,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
      opacity: isDark ? 0.14 : 0.94,
      borderColor: AppColors.cyanWater.withValues(alpha: 0.28),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.cyanWater.withValues(alpha: 0.14),
              border: Border.all(color: AppColors.cyanWater.withValues(alpha: 0.35)),
            ),
            child: const Icon(
              Icons.health_and_safety_rounded,
              color: AppColors.cyanWater,
              size: 28,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            isFiltered
                ? 'Sin registros en esta categoría'
                : 'Bitácora de Bioseguridad Lista',
            textAlign: TextAlign.center,
            style: AppTypography.titleMedium.copyWith(
              fontWeight: FontWeight.w900,
              color: isDark ? Colors.white : AppColors.textPrimaryLight,
            ),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Text(
              isFiltered
                  ? 'Aún no has diligenciado formularios para este filtro. Usa el botón + en la esquina inferior derecha para crear uno nuevo.'
                  : 'Aquí se enlistan únicamente los 4 registros sanitarios que se diligencian directamente en la granja. Toca el botón + para abrir el formulario deseado.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: quickFormatTags.map((tag) {
              final accent = AppColors.accentText(context, tag.$4);
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(
                  color: tag.$4.withValues(alpha: isDark ? 0.12 : 0.09),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: tag.$4.withValues(alpha: 0.28)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(tag.$3, size: 15, color: accent),
                    const SizedBox(width: 6),
                    Text(
                      '${tag.$1} • ${tag.$2}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildSanitaryRecordTile(
    BuildContext context,
    _SanitaryTimelineItem item,
    bool isDark,
  ) {
    final accent = AppColors.accentText(context, item.color);
    final dateLabel = _formatShortDate(item.fecha, item.hora);

    return RepaintBoundary(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _showSanitaryRecordDetailSheet(context, item, isDark),
          child: GlassContainer(
            borderRadius: 18,
            padding: const EdgeInsets.all(14),
            opacity: isDark ? 0.14 : 0.94,
            borderColor: item.alerta
                ? AppColors.coralAction.withValues(alpha: 0.45)
                : item.color.withValues(alpha: isDark ? 0.26 : 0.30),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: item.color.withValues(alpha: isDark ? 0.16 : 0.12),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: item.color.withValues(alpha: 0.32)),
                  ),
                  child: Icon(item.icono, color: accent, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          GlassBadge(text: item.codigo, color: item.color),
                          Text(
                            dateLabel,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                            ),
                          ),
                          if (item.alerta)
                            const GlassBadge(text: 'REVISAR', color: AppColors.coralAction),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.titulo,
                        style: AppTypography.titleSmall.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                          color: isDark ? Colors.white : AppColors.textPrimaryLight,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.subtitulo,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                        ),
                      ),
                      if (item.etiquetas.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: item.etiquetas.map((tag) {
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.06)
                                    : Colors.black.withValues(alpha: 0.04),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                tag,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? Colors.white70 : AppColors.textSecondaryLight,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: isDark ? Colors.white38 : Colors.black38,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showSanitaryRecordDetailSheet(
    BuildContext context,
    _SanitaryTimelineItem item,
    bool isDark,
  ) {
    final accent = AppColors.accentText(context, item.color);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.82,
          ),
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceDarkRaised : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: Border.all(
              color: isDark ? AppColors.glassOverlayBorderDark : AppColors.glassBorderLight,
            ),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            14,
            20,
            20 + MediaQuery.viewPaddingOf(ctx).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : Colors.black12,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: item.color.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(item.icono, color: accent, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              GlassBadge(text: item.codigo, color: item.color),
                              const SizedBox(width: 8),
                              Text(
                                _formatShortDate(item.fecha, item.hora),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark
                                      ? AppColors.textSecondaryDark
                                      : AppColors.textSecondaryLight,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.titulo,
                            style: AppTypography.titleMedium.copyWith(
                              fontWeight: FontWeight.w900,
                              color: isDark ? Colors.white : AppColors.textPrimaryLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ...item.detalles.entries.map((entry) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.04)
                            : AppColors.surfaceLightRaised,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.key.toUpperCase(),
                            style: AppTypography.labelMicro.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            entry.value,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white : AppColors.textPrimaryLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  // ===========================================================================
  // PESTAÑA 2: GENERADOR DE REPORTES (CUADERNO CONSOLIDADO + BENTO PINTEREST)
  // ===========================================================================
  Widget _buildGeneradorReportesTab(
    BuildContext context,
    IcaOfficialReportsEngine engine,
    PondsState pondsState,
    NutritionState nutritionState,
    WaterQualityState waterState,
    SalesState salesState,
    IcaComplianceState icaState,
    bool isDark,
  ) {
    final totalConsolidatedRows = icaState.totalSanitaryRecords +
        pondsState.mortalityRecords.length +
        nutritionState.records.length +
        waterState.recentParameters.length +
        salesState.activeSales.length +
        pondsState.batches.length;

    final cards = <_ReportPinterestCardData>[
      _ReportPinterestCardData(
        codigo: 'F-01',
        titulo: 'Ingreso de Personal y Visitas',
        descripcion:
            'Control de acceso peatonal, filtro epidemiológico de 72 horas, lavado de manos y pediluvio.',
        origen: 'Registros sanitarios',
        metricaPrincipal: '${icaState.personalRecords.length} ingresos',
        notasExtra: const ['Bioseguridad de portería', 'Auditoría Res. 20186'],
        icono: Icons.badge_rounded,
        color: AppColors.cyanWater,
        estimatedWeight: 250,
        onDownload: () => engine.exportF01Personal(),
      ),
      _ReportPinterestCardData(
        codigo: 'F-02',
        titulo: 'Desinfección de Vehículos',
        descripcion:
            'Trazabilidad de placas, transporte de alevinos/alimento, paso por rodiluvio y concentración en ppm.',
        origen: 'Registros sanitarios',
        metricaPrincipal: '${icaState.vehiculoRecords.length} vehículos',
        notasExtra: const ['Rodiluvio + arco de aspersión'],
        icono: Icons.local_shipping_rounded,
        color: AppColors.amberWarning,
        estimatedWeight: 235,
        onDownload: () => engine.exportF02Vehiculos(),
      ),
      _ReportPinterestCardData(
        codigo: 'F-03',
        titulo: 'Necropsias y Hallazgos Clínicos',
        descripcion:
            'Inspección anatomopatológica de branquias, piel, hígado y bazo con concepto de profesional M.V.Z.',
        origen: 'Registros sanitarios',
        metricaPrincipal: '${icaState.necropsiaRecords.length} necropsias',
        notasExtra: const ['Signología externa e interna', 'Vigilancia activa'],
        icono: Icons.biotech_rounded,
        color: AppColors.purpleAnalytics,
        estimatedWeight: 265,
        onDownload: () => engine.exportF03Necropsias(),
      ),
      _ReportPinterestCardData(
        codigo: 'F-04',
        titulo: 'Mortalidad y Bajas Sanitarias',
        descripcion:
            ' Consolidado automático de bajas diarias, biomasa descartada y causas probables por lote.',
        origen: 'Sincronizado de Bitácora',
        metricaPrincipal: '${pondsState.mortalityRecords.length} registros',
        icono: Icons.warning_amber_rounded,
        color: AppColors.coralAction,
        estimatedWeight: 205,
        onDownload: () => engine.exportF04Mortalidad(),
      ),
      _ReportPinterestCardData(
        codigo: 'F-05',
        titulo: 'Alimentación Diaria y FCR',
        descripcion:
            'Kilos suministrados por estanque, tipo de concentrado, raciones diarias y conversión alimenticia.',
        origen: 'Sincronizado de Bitácora',
        metricaPrincipal: '${nutritionState.records.length} raciones',
        notasExtra: const ['Trazabilidad nutricional'],
        icono: Icons.restaurant_rounded,
        color: AppColors.greenBiomass,
        estimatedWeight: 230,
        onDownload: () => engine.exportF05Alimentacion(),
      ),
      _ReportPinterestCardData(
        codigo: 'F-06',
        titulo: 'Limpieza y Desinfección de Áreas',
        descripcion:
            'Protocolos ejecutados en pediluvios, redes, salabardos, bodega de alimento y tanques.',
        origen: 'Registros sanitarios',
        metricaPrincipal: '${icaState.limpiezaRecords.length} protocolos',
        notasExtra: const ['Principio activo y dosis', 'Verificación visual'],
        icono: Icons.cleaning_services_rounded,
        color: AppColors.greenBiomass,
        estimatedWeight: 255,
        onDownload: () => engine.exportF06Limpieza(),
      ),
      _ReportPinterestCardData(
        codigo: 'F-07',
        titulo: 'Tratamientos y Tiempo de Retiro',
        descripcion:
            'Control farmacológico y verificación de días de carencia antes de autorizar cosecha para consumo humano.',
        origen: 'Sincronizado de Lotes',
        metricaPrincipal:
            '${pondsState.batches.where((b) => !b.enPeriodoRetiro).length}/${pondsState.batches.length} lotes inocuos',
        notasExtra: const ['Inocuidad alimentaria'],
        icono: Icons.medical_services_rounded,
        color: AppColors.amberWarning,
        estimatedWeight: 245,
        onDownload: () => engine.exportF07Tratamientos(),
      ),
      _ReportPinterestCardData(
        codigo: 'F-08',
        titulo: 'Inventario Semestral Consolidado',
        descripcion:
            'Balance biológico oficial del semestre seleccionado: población inicial, entradas, bajas, cosechas y densidad.',
        origen: 'Inventario Semestral',
        metricaPrincipal: 'Semestre $_semestreSeleccionado • $_anioSeleccionado',
        notasExtra: const ['Ecuación biológica completa'],
        icono: Icons.inventory_2_rounded,
        color: AppColors.amberWarning,
        estimatedWeight: 250,
        onDownload: () => engine.exportF08InventarioSemestral(
          semestre: _semestreSeleccionado,
          anio: _anioSeleccionado,
        ),
      ),
      _ReportPinterestCardData(
        codigo: 'F-09',
        titulo: 'Parámetros de Calidad de Agua',
        descripcion:
            'Oxígeno disuelto, temperatura, pH, amonio y nitritos medidos en los estanques productivos.',
        origen: 'Sincronizado de Calidad de Agua',
        metricaPrincipal: '${waterState.recentParameters.length} lecturas',
        icono: Icons.water_drop_rounded,
        color: AppColors.cyanWater,
        estimatedWeight: 210,
        onDownload: () => engine.exportF09ParametrosAgua(),
      ),
      _ReportPinterestCardData(
        codigo: 'F-10',
        titulo: 'Cosechas, Ventas y Guías',
        descripcion:
            'Despachos comerciales, peso vivo cosechado, presentación entregada y trazabilidad de comprador.',
        origen: 'Sincronizado de Ventas',
        metricaPrincipal: '${salesState.activeSales.length} despachos',
        notasExtra: const ['Soporte para guía de movilización'],
        icono: Icons.point_of_sale_rounded,
        color: AppColors.greenBiomass,
        estimatedWeight: 235,
        onDownload: () => engine.exportF10CosechasVentas(),
      ),
      _ReportPinterestCardData(
        codigo: 'F-11',
        titulo: 'Trazabilidad de Material Genético',
        descripcion:
            'Origen de ovas y alevinos sembrados, proveedor certificado y número de lote por piscina.',
        origen: 'Sincronizado de Siembras',
        metricaPrincipal: '${pondsState.batches.length} lotes trazados',
        icono: Icons.diversity_2_rounded,
        color: AppColors.purpleAnalytics,
        estimatedWeight: 210,
        onDownload: () => engine.exportF11MaterialGenetico(),
      ),
      _ReportPinterestCardData(
        codigo: 'F-12',
        titulo: 'Monitoreo de Patógenos Oficiales',
        descripcion:
            'Reporte de vigilancia epidemiológica para TiLV, IPN, ISAV y bacteriología en laboratorio autorizado.',
        origen: 'Vigilancia Epidemiológica',
        metricaPrincipal: 'Control sanitario',
        notasExtra: const ['RT-PCR / Microbiología'],
        icono: Icons.coronavirus_rounded,
        color: AppColors.coralAction,
        estimatedWeight: 240,
        onDownload: () => engine.exportF12MonitoreoPatogenos(),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        // PARTE SUPERIOR: Cuaderno de Campo Consolidado
        GlassCard(
          key: const Key('card_cuaderno_consolidado'),
          borderRadius: 22,
          glowColor: AppColors.greenBiomass,
          title: 'CUADERNO DE CAMPO CONSOLIDADO',
          trailingWidget: const GlassBadge(
            text: 'LIBRO MAESTRO 10 HOJAS',
            color: AppColors.greenBiomass,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Unifica automáticamente en un solo archivo Excel (.xlsx) la ficha del predio, alimentación, mortalidad, inventario semestral, calidad de agua, cosechas y todos tus registros sanitarios listos para auditoría.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildMiniStatPill(
                    context,
                    isDark,
                    Icons.folder_special_rounded,
                    '$totalConsolidatedRows registros consolidados',
                    AppColors.greenBiomass,
                  ),
                  _buildMiniStatPill(
                    context,
                    isDark,
                    Icons.verified_rounded,
                    'Formato Oficial Excel',
                    AppColors.cyanWater,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  key: const Key('btn_export_cuaderno'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.greenBiomass,
                    foregroundColor: Colors.black,
                    minimumSize: const Size.fromHeight(48),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    elevation: 2,
                  ),
                  icon: const Icon(Icons.download_for_offline_rounded, size: 20),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'Descargar Cuaderno de Campo Consolidado (.xlsx)',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5),
                    ),
                  ),
                  onPressed: () {
                    engine.exportCuadernoCampoCompleto();
                    _notifyDownload(
                      context,
                      'Cuaderno de Campo Consolidado descargado en Excel.',
                      AppColors.greenBiomass,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'REPORTES INDIVIDUALES EN EXCEL (${cards.length})',
                style: AppTypography.labelMicro.copyWith(
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                ),
              ),
              Text(
                'Descarga directa .xlsx',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.accentText(context, AppColors.cyanWater),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // GRILLA BENTOCARD TIPO PINTEREST (MASONRY BALANCEADO)
        LayoutBuilder(
          builder: (context, constraints) {
            final int colCount = constraints.maxWidth >= 880
                ? 3
                : (constraints.maxWidth >= 560 ? 2 : 1);

            if (colCount == 1) {
              return Column(
                children: [
                  for (int i = 0; i < cards.length; i++) ...[
                    _buildPinterestReportCard(context, cards[i], isDark),
                    if (i < cards.length - 1) const SizedBox(height: 12),
                  ],
                ],
              );
            }

            final columns = List.generate(colCount, (_) => <_ReportPinterestCardData>[]);
            final colHeights = List<double>.filled(colCount, 0.0);

            for (final card in cards) {
              int shortestCol = 0;
              for (int c = 1; c < colCount; c++) {
                if (colHeights[c] < colHeights[shortestCol]) {
                  shortestCol = c;
                }
              }
              columns[shortestCol].add(card);
              colHeights[shortestCol] += card.estimatedWeight;
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int c = 0; c < colCount; c++) ...[
                  Expanded(
                    child: Column(
                      children: [
                        for (int r = 0; r < columns[c].length; r++) ...[
                          _buildPinterestReportCard(context, columns[c][r], isDark),
                          if (r < columns[c].length - 1) const SizedBox(height: 12),
                        ],
                      ],
                    ),
                  ),
                  if (c < colCount - 1) const SizedBox(width: 12),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildPinterestReportCard(
    BuildContext context,
    _ReportPinterestCardData f,
    bool isDark,
  ) {
    final accent = AppColors.accentText(context, f.color);

    return RepaintBoundary(
      child: GlassContainer(
        borderRadius: 20,
        padding: const EdgeInsets.all(16),
        opacity: isDark ? 0.14 : 0.95,
        borderColor: f.color.withValues(alpha: isDark ? 0.28 : 0.30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: f.color.withValues(alpha: isDark ? 0.16 : 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: f.color.withValues(alpha: 0.30)),
                  ),
                  child: Icon(f.icono, color: accent, size: 20),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.black.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        f.metricaPrincipal,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    GlassBadge(text: f.codigo, color: f.color),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              f.titulo,
              style: AppTypography.titleSmall.copyWith(
                fontWeight: FontWeight.w900,
                fontSize: 15,
                color: isDark ? Colors.white : AppColors.textPrimaryLight,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              f.descripcion,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.42,
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
            if (f.notasExtra.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: f.notasExtra.map((nota) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: f.color.withValues(alpha: isDark ? 0.10 : 0.07),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      nota,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.sync_rounded,
                  size: 13,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    f.origen,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: Key('btn_export_${f.codigo}'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: accent,
                  backgroundColor: f.color.withValues(alpha: isDark ? 0.10 : 0.06),
                  side: BorderSide(color: f.color.withValues(alpha: 0.45)),
                  minimumSize: const Size.fromHeight(44),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.file_download_rounded, size: 18),
                label: Text(
                  'Descargar Excel (${f.codigo})',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                ),
                onPressed: () {
                  f.onDownload();
                  _notifyDownload(
                    context,
                    'Reporte ${f.codigo} (${f.titulo}) descargado en Excel.',
                    f.color,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // PESTAÑA 3: INVENTARIO SEMESTRAL (BALANCE BIOLÓGICO CON FECHAS REALES)
  // ===========================================================================
  Widget _buildInventarioSemestralTab(
    BuildContext context,
    IcaOfficialReportsEngine engine,
    PondsState pondsState,
    SalesState salesState,
    bool isDark,
  ) {
    final currentYear = DateTime.now().year;
    final availableYears = [currentYear, currentYear - 1, currentYear - 2];

    final summary = SemesterBalanceCalculator.calculate(
      semestre: _semestreSeleccionado,
      anio: _anioSeleccionado,
      ponds: pondsState.ponds,
      batches: pondsState.batches,
      mortalities: pondsState.mortalityRecords,
      transfers: pondsState.transferRecords,
      sales: salesState.activeSales,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),

        // Barra superior de selección de periodo y exportación F-08
        GlassContainer(
          borderRadius: 20,
          padding: const EdgeInsets.all(16),
          opacity: isDark ? 0.15 : 0.95,
          borderColor: AppColors.amberWarning.withValues(alpha: 0.32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'BALANCE BIOLÓGICO SEMESTRAL',
                        style: AppTypography.labelMicro.copyWith(
                          color: AppColors.accentText(context, AppColors.amberWarning),
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        summary.etiquetaPeriodo,
                        style: AppTypography.titleMedium.copyWith(
                          fontWeight: FontWeight.w900,
                          color: isDark ? Colors.white : AppColors.textPrimaryLight,
                        ),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    key: const Key('btn_export_f08_semestral'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.amberWarning,
                      foregroundColor: Colors.black,
                      minimumSize: const Size(180, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.table_view_rounded, size: 18),
                    label: const Text(
                      'Descargar F-08 Excel',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5),
                    ),
                    onPressed: () {
                      engine.exportF08InventarioSemestral(
                        semestre: _semestreSeleccionado,
                        anio: _anioSeleccionado,
                      );
                      _notifyDownload(
                        context,
                        'Balance Biológico (${summary.etiquetaPeriodo}) exportado en Excel.',
                        AppColors.amberWarning,
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _buildPeriodOptionPill(
                    context: context,
                    isDark: isDark,
                    selected: _semestreSeleccionado == 1,
                    label: 'Semestre I (Ene – Jun)',
                    color: AppColors.amberWarning,
                    onTap: () => setState(() => _semestreSeleccionado = 1),
                  ),
                  _buildPeriodOptionPill(
                    context: context,
                    isDark: isDark,
                    selected: _semestreSeleccionado == 2,
                    label: 'Semestre II (Jul – Dic)',
                    color: AppColors.amberWarning,
                    onTap: () => setState(() => _semestreSeleccionado = 2),
                  ),
                  const SizedBox(width: 6),
                  ...availableYears.map((yr) {
                    return _buildPeriodOptionPill(
                      context: context,
                      isDark: isDark,
                      selected: _anioSeleccionado == yr,
                      label: '$yr',
                      color: AppColors.cyanWater,
                      onTap: () => setState(() => _anioSeleccionado = yr),
                    );
                  }),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4 KPIs Principales del Semestre
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 720;
            final kpiItems = [
              _buildBalanceKpiCard(
                context: context,
                isDark: isDark,
                label: 'POBLACIÓN FINAL',
                value: CurrencyFormatters.formatInt(summary.poblacionFinalTotal),
                unit: 'peces vivos',
                icon: Icons.set_meal_rounded,
                color: AppColors.cyanWater,
              ),
              _buildBalanceKpiCard(
                context: context,
                isDark: isDark,
                label: 'BIOMASA EN AGUA',
                value: summary.biomasaFinalTotalKg.toStringAsFixed(1),
                unit: 'Kg estimados',
                icon: Icons.scale_rounded,
                color: AppColors.greenBiomass,
              ),
              _buildBalanceKpiCard(
                context: context,
                isDark: isDark,
                label: 'DENSIDAD DE CARGA',
                value: summary.densidadPromedioKgM3.toStringAsFixed(2),
                unit: 'Kg/m³ (${summary.volumenProductivoTotalM3.toStringAsFixed(0)} m³)',
                icon: Icons.water_rounded,
                color: AppColors.amberWarning,
              ),
              _buildBalanceKpiCard(
                context: context,
                isDark: isDark,
                label: 'SUPERVIVENCIA',
                value: '${summary.supervivenciaGlobalPct.toStringAsFixed(1)}%',
                unit: 'del periodo',
                icon: Icons.favorite_rounded,
                color: AppColors.purpleAnalytics,
              ),
            ];

            if (isWide) {
              return Row(
                children: [
                  for (int i = 0; i < kpiItems.length; i++) ...[
                    Expanded(child: kpiItems[i]),
                    if (i < kpiItems.length - 1) const SizedBox(width: 10),
                  ],
                ],
              );
            }

            return Column(
              children: [
                Row(
                  children: [
                    Expanded(child: kpiItems[0]),
                    const SizedBox(width: 10),
                    Expanded(child: kpiItems[1]),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: kpiItems[2]),
                    const SizedBox(width: 10),
                    Expanded(child: kpiItems[3]),
                  ],
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),

        // Ecuación Visual Consolidada del Balance Biológico
        GlassContainer(
          borderRadius: 20,
          padding: const EdgeInsets.all(16),
          opacity: isDark ? 0.14 : 0.94,
          borderColor: AppColors.cyanWater.withValues(alpha: 0.25),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ECUACIÓN CONSOLIDADA DEL PERIODO (UNIDADES DE PECES)',
                style: AppTypography.labelMicro.copyWith(
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.9,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _buildEquationStep(
                    context,
                    isDark,
                    'Pob. Inicial',
                    CurrencyFormatters.formatInt(summary.poblacionInicialTotal),
                    AppColors.cyanWater,
                  ),
                  _buildEquationOperator('+', isDark),
                  _buildEquationStep(
                    context,
                    isDark,
                    'Siembras',
                    CurrencyFormatters.formatInt(summary.siembrasTotales),
                    AppColors.greenBiomass,
                  ),
                  _buildEquationOperator('+', isDark),
                  _buildEquationStep(
                    context,
                    isDark,
                    'Entradas',
                    CurrencyFormatters.formatInt(summary.trasladosEntrantesTotales),
                    AppColors.greenBiomass,
                  ),
                  _buildEquationOperator('−', isDark),
                  _buildEquationStep(
                    context,
                    isDark,
                    'Mortalidad',
                    CurrencyFormatters.formatInt(summary.mortalidadTotal),
                    AppColors.coralAction,
                  ),
                  _buildEquationOperator('−', isDark),
                  _buildEquationStep(
                    context,
                    isDark,
                    'Salidas',
                    CurrencyFormatters.formatInt(summary.trasladosSalientesTotales),
                    AppColors.amberWarning,
                  ),
                  _buildEquationOperator('−', isDark),
                  _buildEquationStep(
                    context,
                    isDark,
                    'Cosechas',
                    CurrencyFormatters.formatInt(summary.cosechasTotalesPeces),
                    AppColors.amberWarning,
                  ),
                  _buildEquationOperator('=', isDark),
                  _buildEquationStep(
                    context,
                    isDark,
                    'Población Final',
                    CurrencyFormatters.formatInt(summary.poblacionFinalTotal),
                    AppColors.cyanWater,
                    emphasized: true,
                  ),
                ],
              ),
            ],
          ),
        ),

        if (summary.lotesConDescuadre > 0) ...[
          const SizedBox(height: 12),
          GlassContainer(
            borderRadius: 16,
            padding: const EdgeInsets.all(12),
            opacity: isDark ? 0.16 : 0.94,
            borderColor: AppColors.amberWarning.withValues(alpha: 0.5),
            child: Row(
              children: [
                const Icon(Icons.info_outline_rounded, color: AppColors.amberWarning, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Se detectó diferencia de auditoría en ${summary.lotesConDescuadre} lote(s) respecto al conteo vivo actual. Revisa bajas o ventas históricas sin fecha dentro del lote.',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : AppColors.textPrimaryLight,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 18),
        Text(
          'DESGLOSE BIOLÓGICO POR LOTE (${summary.lotes.length})',
          style: AppTypography.labelMicro.copyWith(
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.0,
          ),
        ),
        const SizedBox(height: 10),

        if (summary.lotes.isEmpty)
          GlassContainer(
            borderRadius: 20,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
            opacity: isDark ? 0.14 : 0.94,
            child: Center(
              child: Column(
                children: [
                  Icon(
                    Icons.inventory_2_outlined,
                    size: 36,
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Sin movimientos biológicos en ${summary.etiquetaPeriodo}',
                    textAlign: TextAlign.center,
                    style: AppTypography.titleSmall.copyWith(
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : AppColors.textPrimaryLight,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Selecciona otro semestre o registra siembras en el módulo de Estanques.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: summary.lotes.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              return _buildBatchBalanceCard(context, summary.lotes[index], isDark);
            },
          ),
      ],
    );
  }

  Widget _buildPeriodOptionPill({
    required BuildContext context,
    required bool isDark,
    required bool selected,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    final accent = AppColors.accentText(context, color);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 38),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? color.withValues(alpha: isDark ? 0.20 : 0.12)
                : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04)),
            borderRadius: BorderRadius.circular(99),
            border: Border.all(
              color: selected ? color.withValues(alpha: 0.6) : Colors.transparent,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? accent : (isDark ? Colors.white70 : AppColors.textSecondaryLight),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBalanceKpiCard({
    required BuildContext context,
    required bool isDark,
    required String label,
    required String value,
    required String unit,
    required IconData icon,
    required Color color,
  }) {
    final accent = AppColors.accentText(context, color);
    return GlassContainer(
      borderRadius: 18,
      padding: const EdgeInsets.all(14),
      opacity: isDark ? 0.14 : 0.95,
      borderColor: color.withValues(alpha: 0.28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.labelMicro.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: AppTypography.titleLarge.copyWith(
              fontSize: 21,
              fontWeight: FontWeight.w900,
              color: isDark ? Colors.white : AppColors.textPrimaryLight,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            unit,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEquationStep(
    BuildContext context,
    bool isDark,
    String label,
    String value,
    Color color, {
    bool emphasized = false,
  }) {
    final accent = AppColors.accentText(context, color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: emphasized
            ? color.withValues(alpha: isDark ? 0.20 : 0.14)
            : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.03)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: emphasized ? color.withValues(alpha: 0.55) : color.withValues(alpha: 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: isDark ? Colors.white : AppColors.textPrimaryLight,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEquationOperator(String op, bool isDark) {
    return Text(
      op,
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w900,
        color: isDark ? Colors.white60 : Colors.black54,
      ),
    );
  }

  Widget _buildBatchBalanceCard(
    BuildContext context,
    BatchSemesterBalance b,
    bool isDark,
  ) {
    return RepaintBoundary(
      child: GlassContainer(
        borderRadius: 18,
        padding: const EdgeInsets.all(15),
        opacity: isDark ? 0.14 : 0.95,
        borderColor: b.tieneDescuadre
            ? AppColors.amberWarning.withValues(alpha: 0.48)
            : AppColors.greenBiomass.withValues(alpha: 0.25),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.water_rounded, size: 18, color: AppColors.cyanWater),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '${b.estanqueNombre} • ${b.especie}',
                        style: AppTypography.titleSmall.copyWith(
                          fontWeight: FontWeight.w900,
                          fontSize: 14.5,
                          color: isDark ? Colors.white : AppColors.textPrimaryLight,
                        ),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    GlassBadge(
                      text: 'Sup. ${b.supervivenciaPct.toStringAsFixed(1)}%',
                      color: AppColors.greenBiomass,
                    ),
                    GlassBadge(
                      text: '${b.biomasaFinalKg.toStringAsFixed(1)} Kg • ${b.densidadKgM3.toStringAsFixed(2)} Kg/m³',
                      color: AppColors.cyanWater,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Lote: ${b.codigoLote} • Peso medio: ${b.pesoPromedioGramos.toStringAsFixed(1)} g',
              style: TextStyle(
                fontSize: 11.5,
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildBatchTermChip(isDark, 'Inicial', '${b.poblacionInicial}', AppColors.cyanWater),
                _buildBatchTermChip(isDark, '+ Siembras', '${b.siembras}', AppColors.greenBiomass),
                if (b.trasladosEntrantes > 0)
                  _buildBatchTermChip(
                    isDark,
                    '+ Entradas',
                    '${b.trasladosEntrantes}',
                    AppColors.greenBiomass,
                  ),
                _buildBatchTermChip(isDark, '− Mortalidad', '${b.mortalidad}', AppColors.coralAction),
                if (b.trasladosSalientes > 0)
                  _buildBatchTermChip(
                    isDark,
                    '− Salidas',
                    '${b.trasladosSalientes}',
                    AppColors.amberWarning,
                  ),
                _buildBatchTermChip(isDark, '− Cosechas', '${b.cosechasPeces}', AppColors.amberWarning),
                _buildBatchTermChip(
                  isDark,
                  '= Final',
                  CurrencyFormatters.formatInt(b.poblacionFinal),
                  AppColors.cyanWater,
                  highlight: true,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBatchTermChip(
    bool isDark,
    String label,
    String value,
    Color color, {
    bool highlight = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: highlight
            ? color.withValues(alpha: isDark ? 0.18 : 0.12)
            : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04)),
        borderRadius: BorderRadius.circular(10),
        border: highlight ? Border.all(color: color.withValues(alpha: 0.45)) : null,
      ),
      child: RichText(
        text: TextSpan(
          style: TextStyle(
            fontSize: 11.5,
            color: isDark ? Colors.white70 : AppColors.textSecondaryLight,
          ),
          children: [
            TextSpan(text: '$label: '),
            TextSpan(
              text: value,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                color: isDark ? Colors.white : AppColors.textPrimaryLight,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMiniStatPill(
    BuildContext context,
    bool isDark,
    IconData icon,
    String text,
    Color color,
  ) {
    final accent = AppColors.accentText(context, color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.14 : 0.10),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: accent),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }

  void _notifyDownload(BuildContext context, String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _formatShortDate(DateTime date, String hora) {
    const months = [
      'ene',
      'feb',
      'mar',
      'abr',
      'may',
      'jun',
      'jul',
      'ago',
      'sep',
      'oct',
      'nov',
      'dic',
    ];
    final m = months[(date.month - 1).clamp(0, 11)];
    final base = '${date.day.toString().padLeft(2, "0")} $m ${date.year}';
    if (hora.trim().isEmpty) return base;
    return '$base • $hora';
  }
}

class _SanitaryTimelineItem {
  final String id;
  final String codigo;
  final _FiltroRegistroSanitario tipo;
  final String titulo;
  final String subtitulo;
  final List<String> etiquetas;
  final bool alerta;
  final DateTime fecha;
  final String hora;
  final DateTime createdAt;
  final IconData icono;
  final Color color;
  final Map<String, String> detalles;

  const _SanitaryTimelineItem({
    required this.id,
    required this.codigo,
    required this.tipo,
    required this.titulo,
    required this.subtitulo,
    required this.etiquetas,
    required this.alerta,
    required this.fecha,
    required this.hora,
    required this.createdAt,
    required this.icono,
    required this.color,
    required this.detalles,
  });
}

class _ReportPinterestCardData {
  final String codigo;
  final String titulo;
  final String descripcion;
  final String origen;
  final String metricaPrincipal;
  final List<String> notasExtra;
  final IconData icono;
  final Color color;
  final double estimatedWeight;
  final VoidCallback onDownload;

  const _ReportPinterestCardData({
    required this.codigo,
    required this.titulo,
    required this.descripcion,
    required this.origen,
    required this.metricaPrincipal,
    this.notasExtra = const [],
    required this.icono,
    required this.color,
    required this.estimatedWeight,
    required this.onDownload,
  });
}
