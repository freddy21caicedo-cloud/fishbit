-- ============================================================================
-- MIGRACIÓN ICA RES. 20186: F-06 LIMPIEZA Y DESINFECCIÓN DE ÁREAS Y EQUIPOS
-- Tabla multi-tenant con políticas RLS alineadas a bioseguridad_personal
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.bioseguridad_limpieza (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  empresa_id UUID NOT NULL,
  unidad_acuicola_id TEXT NOT NULL,
  fecha DATE NOT NULL DEFAULT CURRENT_DATE,
  hora TEXT NOT NULL DEFAULT '07:30',
  tipo_area TEXT NOT NULL,
  area_especifica TEXT NOT NULL,
  procedimiento_realizado TEXT NOT NULL,
  desinfectante_utilizado TEXT NOT NULL DEFAULT 'Amonio Cuaternario 5ta Gen',
  concentracion_dosis TEXT NOT NULL DEFAULT '400 ppm (4 ml/L)',
  tiempo_contacto_minutos INTEGER NOT NULL DEFAULT 15,
  frecuencia TEXT NOT NULL DEFAULT 'Diaria',
  lavado_previo_agua BOOLEAN NOT NULL DEFAULT TRUE,
  verificacion_visual BOOLEAN NOT NULL DEFAULT TRUE,
  responsable TEXT NOT NULL,
  supervisado_por TEXT,
  observaciones TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_bioseguridad_limpieza_empresa_fecha
  ON public.bioseguridad_limpieza (empresa_id, fecha DESC);

ALTER TABLE public.bioseguridad_limpieza ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS bioseguridad_limpieza_tenant_select ON public.bioseguridad_limpieza;
DROP POLICY IF EXISTS bioseguridad_limpieza_tenant_insert ON public.bioseguridad_limpieza;
DROP POLICY IF EXISTS bioseguridad_limpieza_tenant_update ON public.bioseguridad_limpieza;
DROP POLICY IF EXISTS bioseguridad_limpieza_tenant_delete ON public.bioseguridad_limpieza;

CREATE POLICY bioseguridad_limpieza_tenant_select ON public.bioseguridad_limpieza
  FOR SELECT TO authenticated
  USING (empresa_id = (SELECT public.get_auth_empresa_id()) OR (SELECT public.is_superadmin()));

CREATE POLICY bioseguridad_limpieza_tenant_insert ON public.bioseguridad_limpieza
  FOR INSERT TO authenticated
  WITH CHECK (
    (empresa_id = (SELECT public.get_auth_empresa_id()) AND (SELECT public.get_auth_user_role()) = ANY (ARRAY['admin', 'creador', 'master', 'tecnico', 'operario', 'sanitarydirector']))
    OR (SELECT public.is_superadmin())
  );

CREATE POLICY bioseguridad_limpieza_tenant_update ON public.bioseguridad_limpieza
  FOR UPDATE TO authenticated
  USING (
    (empresa_id = (SELECT public.get_auth_empresa_id()) AND (SELECT public.get_auth_user_role()) = ANY (ARRAY['admin', 'creador', 'master', 'tecnico', 'operario', 'sanitarydirector']))
    OR (SELECT public.is_superadmin())
  )
  WITH CHECK (
    (empresa_id = (SELECT public.get_auth_empresa_id()) AND (SELECT public.get_auth_user_role()) = ANY (ARRAY['admin', 'creador', 'master', 'tecnico', 'operario', 'sanitarydirector']))
    OR (SELECT public.is_superadmin())
  );

CREATE POLICY bioseguridad_limpieza_tenant_delete ON public.bioseguridad_limpieza
  FOR DELETE TO authenticated
  USING (
    (empresa_id = (SELECT public.get_auth_empresa_id()) AND (SELECT public.get_auth_user_role()) = ANY (ARRAY['admin', 'creador', 'master']))
    OR (SELECT public.is_superadmin())
  );
