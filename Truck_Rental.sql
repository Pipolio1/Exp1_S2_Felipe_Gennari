/* ===========================================================
   BLOQUE PL/SQL ANÓNIMO
   MÓDULO DE SEGURIDAD – GENERACIÓN DE USUARIO Y CLAVE
   =========================================================== */

-- Truncar tabla antes de la carga
TRUNCATE TABLE usuario_clave;

-- Variable BIND para la fecha de proceso
VAR FECHA_PROCESO VARCHAR2(10);
EXEC :FECHA_PROCESO := TO_CHAR(SYSDATE,'MM/YYYY');

DECLARE
    /* ---------- VARIABLES ESCALARES ---------- */
    v_id_emp            empleado.id_emp%TYPE;                 -- %TYPE 1
    v_numrun_emp        empleado.numrun_emp%TYPE;             -- %TYPE 2
    v_dvrun_emp         empleado.dvrun_emp%TYPE;              -- %TYPE 3
    v_nombre_empleado   VARCHAR2(60);
    v_pnombre           empleado.pnombre_emp%TYPE;
    v_appaterno         empleado.appaterno_emp%TYPE;
    v_sueldo_base       empleado.sueldo_base%TYPE;
    v_fecha_contrato    empleado.fecha_contrato%TYPE;
    v_fecha_nac         empleado.fecha_nac%TYPE;
    v_id_estado_civil   empleado.id_estado_civil%TYPE;
    v_nom_estado_civil  estado_civil.nombre_estado_civil%TYPE;

    v_nombre_usuario    usuario_clave.nombre_usuario%TYPE;
    v_clave_usuario     usuario_clave.clave_usuario%TYPE;

    v_anhos_empresa     PLS_INTEGER;
    v_mes_anho          VARCHAR2(6) := TO_CHAR(SYSDATE,'MMYYYY');

    v_iteraciones       PLS_INTEGER := 0;
    v_total_empleados   PLS_INTEGER := 0;

    /* ---------- CURSOR PARA RECORRER EMPLEADOS ---------- */
    CURSOR cur_emp IS
        SELECT id_emp, numrun_emp, dvrun_emp,
               pnombre_emp, appaterno_emp, sueldo_base,
               fecha_contrato, fecha_nac, id_estado_civil
        FROM   empleado
        WHERE  id_emp BETWEEN 100 AND 320
        ORDER  BY id_emp;
BEGIN
    /* ---------- contar total de empleados a procesar ---------- */
    SELECT COUNT(*) INTO v_total_empleados
    FROM   empleado
    WHERE  id_emp BETWEEN 100 AND 320;

    /* ---------- cursor implícito para obtener estado civil ---------- */
    FOR reg IN cur_emp LOOP
        v_iteraciones := v_iteraciones + 1;

        /* --- variables --- */
        v_id_emp         := reg.id_emp;
        v_numrun_emp     := reg.numrun_emp;
        v_dvrun_emp      := reg.dvrun_emp;
        v_pnombre        := reg.pnombre_emp;
        v_appaterno      := reg.appaterno_emp;
        v_sueldo_base    := reg.sueldo_base;
        v_fecha_contrato := reg.fecha_contrato;
        v_fecha_nac      := reg.fecha_nac;
        v_id_estado_civil:= reg.id_estado_civil;

        /* ---------- calcular años en la empresa (redondeado) ---------- */
        v_anhos_empresa := ROUND(MONTHS_BETWEEN(SYSDATE, v_fecha_contrato)/12,0);

        /* ---------- obtener nombre estado civil en minúscula ---------- */
        SELECT LOWER(SUBSTR(nombre_estado_civil,1,1))
        INTO   v_nom_estado_civil
        FROM   estado_civil
        WHERE  id_estado_civil = v_id_estado_civil;

        /* ===========================================================
           CONSTRUCCIÓN DEL NOMBRE DE USUARIO
           =========================================================== */
        v_nombre_usuario :=
            v_nom_estado_civil||                                 -- 1) 1ª letra estado civil
            SUBSTR(LOWER(v_pnombre),1,3)||                       -- 2) 3 primeras del pnombre
            LENGTH(v_pnombre)||                                  -- 3) largo pnombre
            '*'||                                                -- 4) asterisco
            SUBSTR(TO_CHAR(ROUND(v_sueldo_base,0)),-1)||         -- 5) último dígito sueldo
            v_dvrun_emp||                                        -- 6) dv run
            v_anhos_empresa||                                    -- 7) años en empresa
            CASE WHEN v_anhos_empresa < 10 THEN 'X' END;         -- 8) X si <10 años

        /* ===========================================================
           CONSTRUCCIÓN DE LA CLAVE
           =========================================================== */
        DECLARE
            v_tercer_dig_run    CHAR(1) := SUBSTR(v_numrun_emp,3,1);
            v_anho_nac_mas2     VARCHAR2(4) := TO_CHAR(TO_NUMBER(TO_CHAR(v_fecha_nac,'YYYY'))+2);
            v_tres_ult_sueldo   VARCHAR2(3) := LPAD(SUBSTR(TO_CHAR(ROUND(v_sueldo_base,0)-1),-3),3,'0');
            v_dos_letras        VARCHAR2(2);
            v_len_ap            PLS_INTEGER := LENGTH(v_appaterno);
        BEGIN
            /* ----- selección de 2 letras según estado civil ----- */
            CASE v_id_estado_civil
                WHEN 10 THEN v_dos_letras := SUBSTR(LOWER(v_appaterno),1,2);      -- casado
                WHEN 20 THEN v_dos_letras := SUBSTR(LOWER(v_appaterno),1,1)||
                                             SUBSTR(LOWER(v_appaterno),v_len_ap,1); -- divorciado
                WHEN 30 THEN v_dos_letras := SUBSTR(LOWER(v_appaterno),1,1)||
                                             SUBSTR(LOWER(v_appaterno),v_len_ap,1); -- soltero
                WHEN 40 THEN v_dos_letras := SUBSTR(LOWER(v_appaterno),v_len_ap-2,2); -- viudo
                WHEN 50 THEN v_dos_letras := SUBSTR(LOWER(v_appaterno),v_len_ap-1,2); -- separado
                WHEN 60 THEN v_dos_letras := SUBSTR(LOWER(v_appaterno),1,2);      -- unión civil
            END CASE;

            v_clave_usuario :=
                v_tercer_dig_run||           -- 1) 3er dígito run
                v_anho_nac_mas2||            -- 2) año nac + 2
                v_tres_ult_sueldo||          -- 3) 3 últimos dígitos (sueldo-1)
                v_dos_letras||               -- 4) 2 letras ap según estado civil
                v_id_emp||                   -- 5) id empleado
                v_mes_anho;                  -- 6) mesaño ejecución
        END;

        /* ---------- guardar en la tabla ---------- */
        INSERT INTO usuario_clave (id_emp, numrun_emp, dvrun_emp, nombre_empleado,
                                   nombre_usuario, clave_usuario)
        VALUES (v_id_emp, v_numrun_emp, v_dvrun_emp,
                INITCAP(v_pnombre)||' '||INITCAP(v_appaterno),
                v_nombre_usuario, v_clave_usuario);
    END LOOP;

    /* ---------- VALIDACIÓN DE ITERACIONES ---------- */
    IF v_iteraciones = v_total_empleados THEN
        COMMIT;
        DBMS_OUTPUT.PUT_LINE('Proceso finalizado OK. Empleados procesados: '||v_iteraciones);
    ELSE
        ROLLBACK;
        RAISE_APPLICATION_ERROR(-20001,'Error: iteraciones incompletas.');
    END IF;
END;
/

/* ---------- TESTEO ---------- */
SELECT * FROM usuario_clave ORDER BY id_emp;