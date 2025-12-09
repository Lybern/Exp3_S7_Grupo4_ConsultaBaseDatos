-- Punto como separador decimal
ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,';

/*-----------------------------------------------------------------------------
    CASO 1
----------------------------------------------------------------------------- */

CREATE OR REPLACE SYNONYM SYN_TRABAJADOR FOR TRABAJADOR;
CREATE OR REPLACE SYNONYM SYN_BONO_ANTIGUEDAD FOR BONO_ANTIGUEDAD;
CREATE OR REPLACE SYNONYM SYN_TICKETS_CONCIERTO FOR TICKETS_CONCIERTO;

-- Limpieza previa (opcional)
DELETE FROM DETALLE_BONIFICACIONES_TRABAJADOR;

-- Inserción Ordenada
INSERT INTO DETALLE_BONIFICACIONES_TRABAJADOR (
    NUM,
    RUT,
    NOMBRE_TRABAJADOR,
    SUELDO_BASE,
    NUM_TICKET,
    DIRECCION,
    SISTEMA_SALUD,
    MONTO,
    BONIF_X_TICKET,
    SIMULACION_X_TICKET,
    SIMULACION_ANTIGUEDAD
)
SELECT 
    SEQ_DET_BONIF.NEXTVAL, -- La secuencia se aplica AHORA a los datos ya ordenados
    datos_ordenados.*
FROM (
    SELECT 
        TO_CHAR(t.numrut) || '-' || t.dvrut AS RUT,
        INITCAP(t.nombre || ' ' || t.appaterno || ' ' || t.apmaterno) AS NOMBRE_TRABAJADOR,
        t.sueldo_base,
        NVL(TO_CHAR(tc.nro_ticket), 'No hay info') AS NUM_TICKET,
        t.direccion,
        i.nombre_isapre,
        NVL(tc.monto_ticket, 0) AS MONTO,
        -- Calculo Bonificación Ticket
        ROUND(
            CASE 
                WHEN NVL(tc.monto_ticket, 0) <= 50000 THEN 0
                WHEN NVL(tc.monto_ticket, 0) <= 100000 THEN NVL(tc.monto_ticket, 0) * 0.05
                ELSE NVL(tc.monto_ticket, 0) * 0.07
            END
        ) AS BONIF_X_TICKET,
        -- Simulación Sueldo + Bono Ticket
        ROUND(
            t.sueldo_base + 
            CASE 
                WHEN NVL(tc.monto_ticket, 0) <= 50000 THEN 0
                WHEN NVL(tc.monto_ticket, 0) <= 100000 THEN NVL(tc.monto_ticket, 0) * 0.05
                ELSE NVL(tc.monto_ticket, 0) * 0.07
            END
        ) AS SIMULACION_X_TICKET,
        -- Simulacion Antiguedad
        ROUND(t.sueldo_base * (1 + ba.porcentaje)) AS SIMULACION_ANTIGUEDAD
    FROM 
        SYN_TRABAJADOR t
        JOIN ISAPRE i ON t.cod_isapre = i.cod_isapre
        LEFT JOIN SYN_TICKETS_CONCIERTO tc ON t.numrut = tc.numrut_t
        JOIN COMUNA_CIUDAD cc ON t.id_ciudad = cc.id_ciudad 
        JOIN SYN_BONO_ANTIGUEDAD ba ON TRUNC(MONTHS_BETWEEN(SYSDATE, t.fecing)/12) BETWEEN ba.limite_inferior AND ba.limite_superior
    WHERE 
        i.porc_descto_isapre > 4 
        AND (MONTHS_BETWEEN(SYSDATE, t.fecnac)/12) < 50
    -- EL ORDENAMIENTO OCURRE AQUÍ ADENTRO
    ORDER BY 
        NVL(tc.monto_ticket, 0) DESC, 
        INITCAP(t.nombre || ' ' || t.appaterno || ' ' || t.apmaterno) ASC
) datos_ordenados;

COMMIT;
/* -----------------------------------------------------------------------------
   REPORTE CASO 1
   ----------------------------------------------------------------------------- */
SELECT * FROM DETALLE_BONIFICACIONES_TRABAJADOR
ORDER BY MONTO DESC, NOMBRE_TRABAJADOR;

/*-----------------------------------------------------------------------------
    CASO 2
----------------------------------------------------------------------------- */

CREATE OR REPLACE SYNONYM SYN_BONO_ESCOLAR FOR BONO_ESCOLAR;
CREATE OR REPLACE SYNONYM SYN_TIPO_TRABAJADOR FOR TIPO_TRABAJADOR;

-- Creación de la Vista
CREATE OR REPLACE VIEW V_AUMENTOS_ESTUDIOS AS
SELECT 
    TO_CHAR(t.numrut, '99G999G999') || '-' || t.dvrut AS RUT_TRABAJADOR,
    INITCAP(t.nombre || ' ' || t.appaterno || ' ' || t.apmaterno) AS TRABAJADOR,
    be.descrip AS DESCRIP,
    -- Formato '000000X' para el porcentaje
    LPAD(be.porc_bono, 7, '0') AS PCT_ESTUDIOS, 
    t.sueldo_base AS SUELDO_ACTUAL,
    ROUND(t.sueldo_base * (be.porc_bono / 100)) AS AUMENTO,
    TO_CHAR(ROUND(t.sueldo_base + (t.sueldo_base * (be.porc_bono / 100))), '$99G999G999') AS SUELDO_AUMENTADO
FROM 
    TRABAJADOR t
    JOIN SYN_BONO_ESCOLAR be ON t.id_escolaridad_t = be.id_escolar
    JOIN SYN_TIPO_TRABAJADOR tt ON t.id_categoria_t = tt.id_categoria
WHERE 
    tt.desc_categoria = 'CAJERO' 
    OR
    (SELECT COUNT(*) 
     FROM ASIGNACION_FAMILIAR af 
     WHERE af.numrut_t = t.numrut) IN (1, 2)
ORDER BY 
    be.porc_bono ASC, 
    TRABAJADOR ASC;

-- Reporte
SELECT * FROM V_AUMENTOS_ESTUDIOS ORDER BY 4, 1;


/* -----------------------------------------------------------------------------
   CASO 3
   ----------------------------------------------------------------------------- */

-- 1. Indice busqueda ap materno
CREATE INDEX IDX_TRABAJADOR_APM ON TRABAJADOR(apmaterno);

-- 2. Indice búsquedas con UPPER 
CREATE INDEX IDX_TRABAJADOR_APM_UPPER ON TRABAJADOR(UPPER(apmaterno));
