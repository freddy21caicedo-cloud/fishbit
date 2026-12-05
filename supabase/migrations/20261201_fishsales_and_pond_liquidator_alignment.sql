-- ==============================================================================
-- Migration: 20261201_fishsales_and_pond_liquidator_alignment.sql
-- Module: FishBit Sales (sales_harvest) & Liquidador de Estanques (finance_payroll)
-- Target: Supabase PostgreSQL (FishBit Finance 2.0)
-- Idempotency: 100% idempotent (safe to execute multiple times)
-- ==============================================================================

BEGIN;

-- ------------------------------------------------------------------------------
-- 1. ALINEACIÓN DE public.clientes (SAL-02: Cédula/NIT y Dirección)
-- ------------------------------------------------------------------------------
ALTER TABLE public.clientes
  ADD COLUMN IF NOT EXISTS cedula_nit TEXT,
  ADD COLUMN IF NOT EXISTS direccion TEXT;

CREATE INDEX IF NOT EXISTS idx_clientes_empresa_cedula
  ON public.clientes(empresa_id, cedula_nit);

-- ------------------------------------------------------------------------------
-- 2. ALINEACIÓN DE public.ventas_lotes (SAL-01, SAL-05, ART-05: Mermas, Cartera y Anulación)
-- ------------------------------------------------------------------------------
ALTER TABLE public.ventas_lotes
  ADD COLUMN IF NOT EXISTS estanque_id UUID REFERENCES public.estanques(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS cliente_cedula_nit TEXT,
  ADD COLUMN IF NOT EXISTS tipo_venta TEXT NOT NULL DEFAULT 'vivo',
  ADD COLUMN IF NOT EXISTS cantidad_peces INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS peso_vivo_kg NUMERIC,
  ADD COLUMN IF NOT EXISTS peso_arreglado_kg NUMERIC,
  ADD COLUMN IF NOT EXISTS merma_kg NUMERIC NOT NULL DEFAULT 0.0,
  ADD COLUMN IF NOT EXISTS merma_pct NUMERIC NOT NULL DEFAULT 0.0,
  ADD COLUMN IF NOT EXISTS merma_g_por_pez NUMERIC NOT NULL DEFAULT 0.0,
  ADD COLUMN IF NOT EXISTS base_cobro TEXT NOT NULL DEFAULT 'peso_vivo',
  ADD COLUMN IF NOT EXISTS metodo_pago TEXT NOT NULL DEFAULT 'Efectivo',
  ADD COLUMN IF NOT EXISTS fecha_vencimiento_pago DATE,
  ADD COLUMN IF NOT EXISTS fecha_cobro TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS es_cosecha_total BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS anulada BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS motivo_anulacion TEXT,
  ADD COLUMN IF NOT EXISTS anulada_en TIMESTAMPTZ;

-- Backfill de registros históricos para mantener consistencia analítica
UPDATE public.ventas_lotes v
SET
  peso_vivo_kg = COALESCE(v.peso_vivo_kg, v.biomasa_vendida_kg),
  peso_arreglado_kg = COALESCE(v.peso_arreglado_kg, v.biomasa_vendida_kg),
  estanque_id = COALESCE(
    v.estanque_id,
    (SELECT l.estanque_id FROM public.lotes l WHERE l.id = v.lote_id LIMIT 1)
  )
WHERE v.peso_vivo_kg IS NULL OR v.peso_arreglado_kg IS NULL OR v.estanque_id IS NULL;

CREATE INDEX IF NOT EXISTS idx_ventas_lotes_empresa_unidad_fecha
  ON public.ventas_lotes(empresa_id, unidad_acuicola_id, creado_en DESC);

CREATE INDEX IF NOT EXISTS idx_ventas_lotes_empresa_lote_activas
  ON public.ventas_lotes(empresa_id, lote_id)
  WHERE anulada = false;

CREATE INDEX IF NOT EXISTS idx_ventas_lotes_estanque_id
  ON public.ventas_lotes(estanque_id);

-- ------------------------------------------------------------------------------
-- 3. TABLA CANÓNICA public.liquidaciones_estanques (LIQ-01: Cierre y Conciliación)
-- ------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.liquidaciones_estanques (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    empresa_id UUID NOT NULL REFERENCES public.empresas(id) ON DELETE CASCADE,
    unidad_acuicola_id UUID NOT NULL,
    estanque_id UUID NOT NULL REFERENCES public.estanques(id) ON DELETE CASCADE,
    lote_id UUID REFERENCES public.lotes(id) ON DELETE SET NULL,
    estanque_nombre TEXT NOT NULL,
    codigo_lote TEXT,
    especie TEXT NOT NULL,
    biomasa_real_vendida_kg NUMERIC NOT NULL DEFAULT 0.0,
    peso_arreglado_total_kg NUMERIC NOT NULL DEFAULT 0.0,
    merma_total_kg NUMERIC NOT NULL DEFAULT 0.0,
    peso_promedio_final_g NUMERIC NOT NULL DEFAULT 0.0,
    precio_venta_kg NUMERIC NOT NULL DEFAULT 0.0,
    poblacion_esperada INTEGER NOT NULL DEFAULT 0,
    poblacion_probable_final INTEGER NOT NULL DEFAULT 0,
    peces_cosechados_reales INTEGER NOT NULL DEFAULT 0,
    mortalidad_oculta_peces INTEGER NOT NULL DEFAULT 0,
    perdida_alevino_cop NUMERIC NOT NULL DEFAULT 0.0,
    perdida_alimento_cop NUMERIC NOT NULL DEFAULT 0.0,
    venta_no_percibida_cop NUMERIC NOT NULL DEFAULT 0.0,
    fca_real NUMERIC NOT NULL DEFAULT 0.0,
    cpk_real_final NUMERIC NOT NULL DEFAULT 0.0,
    costo_total_estanque NUMERIC NOT NULL DEFAULT 0.0,
    ingreso_real_venta NUMERIC NOT NULL DEFAULT 0.0,
    ingresos_fishsales_cop NUMERIC NOT NULL DEFAULT 0.0,
    despachos_vinculados_count INTEGER NOT NULL DEFAULT 0,
    utilidad_real NUMERIC NOT NULL DEFAULT 0.0,
    score_estabilidad INTEGER NOT NULL DEFAULT 0,
    cerro_lote BOOLEAN NOT NULL DEFAULT false,
    observaciones TEXT,
    creado_en TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- Asegurar columnas adicionales si la tabla ya había sido creada manualmente
ALTER TABLE public.liquidaciones_estanques
  ADD COLUMN IF NOT EXISTS codigo_lote TEXT,
  ADD COLUMN IF NOT EXISTS peso_arreglado_total_kg NUMERIC NOT NULL DEFAULT 0.0,
  ADD COLUMN IF NOT EXISTS merma_total_kg NUMERIC NOT NULL DEFAULT 0.0,
  ADD COLUMN IF NOT EXISTS peces_cosechados_reales INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS ingresos_fishsales_cop NUMERIC NOT NULL DEFAULT 0.0,
  ADD COLUMN IF NOT EXISTS despachos_vinculados_count INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS cerro_lote BOOLEAN NOT NULL DEFAULT false;

CREATE INDEX IF NOT EXISTS idx_liquidaciones_empresa_unidad_fecha
  ON public.liquidaciones_estanques(empresa_id, unidad_acuicola_id, creado_en DESC);

CREATE INDEX IF NOT EXISTS idx_liquidaciones_lote_id
  ON public.liquidaciones_estanques(lote_id);

CREATE INDEX IF NOT EXISTS idx_liquidaciones_estanque_id
  ON public.liquidaciones_estanques(estanque_id);

-- Políticas RLS Multi-Tenant para liquidaciones_estanques
ALTER TABLE public.liquidaciones_estanques ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS liquidaciones_estanques_tenant_select ON public.liquidaciones_estanques;
DROP POLICY IF EXISTS liquidaciones_estanques_tenant_insert ON public.liquidaciones_estanques;
DROP POLICY IF EXISTS liquidaciones_estanques_tenant_update ON public.liquidaciones_estanques;
DROP POLICY IF EXISTS liquidaciones_estanques_tenant_delete ON public.liquidaciones_estanques;

CREATE POLICY liquidaciones_estanques_tenant_select ON public.liquidaciones_estanques
  FOR SELECT TO authenticated
  USING (
    empresa_id = (SELECT public.get_auth_empresa_id())
    OR (SELECT public.is_superadmin())
  );

CREATE POLICY liquidaciones_estanques_tenant_insert ON public.liquidaciones_estanques
  FOR INSERT TO authenticated
  WITH CHECK (
    (empresa_id = (SELECT public.get_auth_empresa_id())
     AND (SELECT public.get_auth_user_role()) = ANY (ARRAY['admin', 'creador', 'master', 'tecnico']))
    OR (SELECT public.is_superadmin())
  );

CREATE POLICY liquidaciones_estanques_tenant_update ON public.liquidaciones_estanques
  FOR UPDATE TO authenticated
  USING (
    (empresa_id = (SELECT public.get_auth_empresa_id())
     AND (SELECT public.get_auth_user_role()) = ANY (ARRAY['admin', 'creador', 'master']))
    OR (SELECT public.is_superadmin())
  )
  WITH CHECK (empresa_id = (SELECT public.get_auth_empresa_id()));

CREATE POLICY liquidaciones_estanques_tenant_delete ON public.liquidaciones_estanques
  FOR DELETE TO authenticated
  USING (
    (empresa_id = (SELECT public.get_auth_empresa_id())
     AND (SELECT public.get_auth_user_role()) = ANY (ARRAY['admin', 'creador', 'master']))
    OR (SELECT public.is_superadmin())
  );

-- ------------------------------------------------------------------------------
-- 4. INTEGRACIÓN CON LEDGER INMUTABLE public.auditoria_costos
-- ------------------------------------------------------------------------------
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'auditoria_costos'
  ) THEN
    ALTER TABLE public.auditoria_costos
      DROP CONSTRAINT IF EXISTS auditoria_costos_entidad_tipo_check;

    ALTER TABLE public.auditoria_costos
      ADD CONSTRAINT auditoria_costos_entidad_tipo_check
      CHECK (entidad_tipo IN ('Lote', 'Nomina', 'Jornal', 'Factura', 'Alimentacion', 'Venta', 'Capex', 'Energia', 'Liquidacion'));
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.fn_record_cost_audit_log()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_empresa_id UUID;
    v_entidad_tipo TEXT;
    v_entidad_id UUID;
    v_accion TEXT;
    v_old JSONB := NULL;
    v_new JSONB := NULL;
    v_user_email TEXT;
BEGIN
    v_accion := TG_OP;

    IF TG_OP = 'DELETE' THEN
        v_empresa_id := OLD.empresa_id;
        v_entidad_id := OLD.id;
        v_old := to_jsonb(OLD);
    ELSE
        v_empresa_id := NEW.empresa_id;
        v_entidad_id := NEW.id;
        v_new := to_jsonb(NEW);
        IF TG_OP = 'UPDATE' THEN
            v_old := to_jsonb(OLD);
        END IF;
    END IF;

    CASE TG_TABLE_NAME
        WHEN 'registros_nomina' THEN v_entidad_tipo := 'Nomina';
        WHEN 'facturas' THEN v_entidad_tipo := 'Factura';
        WHEN 'ventas_lotes' THEN
            v_entidad_tipo := 'Venta';
            IF TG_OP = 'UPDATE' AND COALESCE((v_old->>'anulada')::boolean, false) = false AND COALESCE((v_new->>'anulada')::boolean, false) = true THEN
                v_accion := 'ANULACION';
            END IF;
        WHEN 'liquidaciones_estanques' THEN
            v_entidad_tipo := 'Liquidacion';
            IF TG_OP = 'INSERT' THEN
                v_accion := 'CIERRE_CICLO';
            END IF;
        WHEN 'lotes' THEN v_entidad_tipo := 'Lote';
        WHEN 'inversiones_capex' THEN v_entidad_tipo := 'Capex';
        WHEN 'recibos_energia' THEN v_entidad_tipo := 'Energia';
        ELSE v_entidad_tipo := 'Lote';
    END CASE;

    BEGIN
        SELECT email INTO v_user_email FROM auth.users WHERE id = auth.uid();
    EXCEPTION WHEN OTHERS THEN
        v_user_email := NULL;
    END;

    INSERT INTO public.auditoria_costos (
        empresa_id,
        entidad_tipo,
        entidad_id,
        accion,
        valores_anteriores,
        valores_nuevos,
        usuario_id,
        usuario_email,
        creado_en
    ) VALUES (
        v_empresa_id,
        v_entidad_tipo,
        v_entidad_id,
        v_accion,
        v_old,
        v_new,
        auth.uid(),
        v_user_email,
        timezone('utc'::text, now())
    );

    RETURN COALESCE(NEW, OLD);
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_liquidaciones ON public.liquidaciones_estanques;
CREATE TRIGGER trg_audit_liquidaciones
    AFTER INSERT OR UPDATE OR DELETE ON public.liquidaciones_estanques
    FOR EACH ROW
    EXECUTE FUNCTION public.fn_record_cost_audit_log();

COMMIT;
