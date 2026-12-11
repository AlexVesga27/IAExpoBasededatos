-- IAExpo - Tercera entrega. Guion unico para una base PostgreSQL vacia.
-- Tablas
CREATE TABLE usuario (
    id_usuario integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre varchar(100) NOT NULL,
    apellido varchar(100) NOT NULL,
    correo varchar(254) NOT NULL UNIQUE,
    fecha_nacimiento date NOT NULL,
    contrasena_hash text NOT NULL,
    estado varchar(15) NOT NULL DEFAULT 'Activo'
        CHECK (estado IN ('Activo', 'Inactivo')),
    fecha_registro timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
    rol varchar(20) NOT NULL DEFAULT 'Usuario'
        CHECK (rol IN ('Usuario', 'Administrador')),
    objetivo_personal text
);
CREATE TABLE exposicion (
    id_exposicion integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_usuario integer NOT NULL REFERENCES usuario(id_usuario) ON DELETE CASCADE,
    titulo varchar(200) NOT NULL,
    descripcion text,
    objetivo text,
    modalidad varchar(10) NOT NULL DEFAULT 'Libre'
        CHECK (modalidad IN ('Libre', 'Guiada')),
    fecha_creacion timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
    tiempo_objetivo_minutos integer NOT NULL DEFAULT 0
        CHECK (tiempo_objetivo_minutos BETWEEN 0 AND 1440),
		
    -- El objetivo debe ser coherente con la modalidad.
    CONSTRAINT ck_exposicion_objetivo_modalidad CHECK ((modalidad = 'Libre' AND objetivo IS NULL)
        OR (modalidad = 'Guiada' AND (objetivo IS NULL OR length(btrim(objetivo)) > 0))
    )
);
CREATE TABLE sesion (
    id_sesion integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_exposicion integer NOT NULL,
    fecha_inicio timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
    fecha_fin timestamp,
    estado varchar(15) NOT NULL DEFAULT 'EnCurso'
        CHECK (estado IN ('EnCurso', 'Pausada', 'Finalizada', 'Cancelada', 'Interrumpida')),
    duracion_activa interval DEFAULT interval '0',
    tramo_activo_desde timestamp,
    ultima_actividad timestamp NOT NULL,
    id_instancia uuid,
    version bigint NOT NULL DEFAULT 0,
    duracion_exacta boolean NOT NULL DEFAULT true,
    FOREIGN KEY (id_exposicion)
        REFERENCES exposicion(id_exposicion) ON DELETE CASCADE,
	  
	-- Restriccion de integridad: la fecha de fin no puede ser anterior al inicio.
	CONSTRAINT ck_sesion_fecha_fin CHECK (fecha_fin IS NULL OR fecha_fin >= fecha_inicio),
	
	-- Restriccion de integridad: el estado determina si la sesion tiene fecha de fin.
	CONSTRAINT ck_sesion_estado_fecha_fin CHECK (
	    (estado IN ('EnCurso', 'Pausada') AND fecha_fin IS NULL)
	    OR
	    (estado IN ('Finalizada', 'Cancelada', 'Interrumpida') AND fecha_fin IS NOT NULL)
	),
	
	-- Restriccion de integridad: mantiene coherentes fechas, duracion, estado e identificador.
	CONSTRAINT ck_sesion_consistencia CHECK ( version >= 0
	    AND ultima_actividad >= fecha_inicio
	    AND (fecha_fin IS NULL OR fecha_fin = ultima_actividad)
	    AND ((estado = 'EnCurso' AND tramo_activo_desde IS NOT NULL AND tramo_activo_desde = ultima_actividad)
	        OR (estado <> 'EnCurso' AND tramo_activo_desde IS NULL) )
	    AND (duracion_activa IS NULL OR (duracion_activa >= interval '0' AND duracion_activa <= ultima_actividad - fecha_inicio)
	    )
	    AND (NOT duracion_exacta OR duracion_activa IS NOT NULL)
	    AND (
	        id_instancia IS NULL
	        OR id_instancia <> '00000000-0000-0000-0000-000000000000'::uuid
	    )
	)
);
CREATE TABLE grabacion (
    id_grabacion integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_sesion integer NOT NULL UNIQUE REFERENCES sesion(id_sesion) ON DELETE CASCADE,
    ruta_archivo text NOT NULL,
    duracion_segundos double precision NOT NULL DEFAULT 0
        CHECK (duracion_segundos >= 0 AND duracion_segundos < 'Infinity'),
    fecha_grabacion timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (id_grabacion, id_sesion)
);
CREATE TABLE transcripcion (
    id_transcripcion integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_sesion integer NOT NULL UNIQUE REFERENCES sesion(id_sesion) ON DELETE CASCADE,
    UNIQUE (id_transcripcion, id_sesion),
    texto_completo text NOT NULL DEFAULT '',
    fecha_transcripcion timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
    id_grabacion integer,
    audio_sha256 varchar(64),
    motor varchar(80),
    modelo varchar(160),
    idioma varchar(15),
    estado varchar(20) NOT NULL DEFAULT 'NoVerificada' CHECK (estado IN ('NoVerificada', 'Completada', 'Parcial')),
    version bigint NOT NULL DEFAULT 0,
    duracion_audio_segundos double precision,
    FOREIGN KEY (id_grabacion, id_sesion)
        REFERENCES grabacion(id_grabacion, id_sesion) ON DELETE CASCADE,
    -- La transcripcion debe tener los datos requeridos segun su estado.
    CONSTRAINT ck_transcripcion_estado_y_datos CHECK (
        version >= 0
        AND (estado = 'NoVerificada' OR (
            id_grabacion IS NOT NULL
            AND audio_sha256 IS NOT NULL
            AND audio_sha256 ~ '^[0-9A-F]{64}$'
            AND motor IS NOT NULL AND length(btrim(motor)) > 0
            AND modelo IS NOT NULL AND length(btrim(modelo)) > 0
            AND idioma IS NOT NULL AND length(btrim(idioma)) > 0
            AND duracion_audio_segundos IS NOT NULL
            AND duracion_audio_segundos >= 0
            AND duracion_audio_segundos < 'Infinity'
        ))
    )
);
CREATE TABLE segmento_transcripcion (
    id_transcripcion integer NOT NULL REFERENCES transcripcion(id_transcripcion) ON DELETE CASCADE,
    numero integer NOT NULL CHECK (numero > 0),
    texto text NOT NULL CHECK (length(btrim(texto)) > 0),
    inicio_segundos double precision NOT NULL CHECK (inicio_segundos >= 0 AND inicio_segundos < 'Infinity'),
    fin_segundos double precision NOT NULL CHECK (fin_segundos >= inicio_segundos AND fin_segundos < 'Infinity'),
    confianza double precision CHECK (confianza BETWEEN 0 AND 1),
    PRIMARY KEY (id_transcripcion, numero)
);
CREATE TABLE metrica_sesion (
    id_metrica integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_sesion integer NOT NULL REFERENCES sesion(id_sesion) ON DELETE CASCADE,
    segundo_inicio double precision NOT NULL,
    segundo_fin double precision NOT NULL,
    palabras_por_minuto double precision,
    cantidad_palabras integer NOT NULL,
    cantidad_muletillas integer NOT NULL,
    cantidad_pausas integer NOT NULL,
    duracion_pausas_segundos double precision NOT NULL,
    fecha_registro timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
    id_transcripcion integer,
    version_transcripcion bigint,
    configuracion_sha256 varchar(64),
    version_analisis bigint NOT NULL DEFAULT 0,
    tiene_detalle boolean NOT NULL DEFAULT false,
    id_metrica_detalle integer GENERATED ALWAYS AS(CASE WHEN tiene_detalle THEN id_metrica ELSE NULL END) STORED UNIQUE,
    texto_analizado text,
    configuracion_aplicada text,
    es_definitivo boolean,
    cobertura_completa boolean,
    duracion_sesion_segundos double precision,
    tiempo_reconocido_segundos double precision,
    palabras_por_minuto_habla double precision,
    palabras_con_tiempo integer,
    pausas_normales integer,
    pausas_prolongadas integer,
    pausa_maxima_segundos double precision,
    observaciones text,
    FOREIGN KEY (id_transcripcion, id_sesion)
        REFERENCES transcripcion(id_transcripcion, id_sesion) ON DELETE CASCADE,
    -- El intervalo de analisis debe ser valido.
    CONSTRAINT ck_metrica_intervalo CHECK (
        segundo_inicio >= 0 AND segundo_inicio < 'Infinity'
        AND segundo_fin >= segundo_inicio AND segundo_fin < 'Infinity'
        AND (segundo_fin > segundo_inicio OR cantidad_palabras = 0)
    ),
    -- La velocidad de habla debe ser valida.
    CONSTRAINT ck_metrica_ppm CHECK (
        palabras_por_minuto IS NULL OR
        (palabras_por_minuto >= 0 AND palabras_por_minuto < 'Infinity')
    ),
    -- Los conteos y la duracion de pausas deben ser validos.
    CONSTRAINT ck_metrica_conteos CHECK (
        cantidad_palabras >= 0 AND cantidad_muletillas >= 0 AND cantidad_pausas >= 0
        AND duracion_pausas_segundos >= 0
        AND duracion_pausas_segundos < 'Infinity'
        AND duracion_pausas_segundos <= segundo_fin - segundo_inicio
    ),
    -- La version y configuracion de transcripcion deben ser coherentes.
    CONSTRAINT ck_metrica_version_transcripcion CHECK (
        version_analisis >= 0
        AND (id_transcripcion IS NULL OR (
            version_transcripcion IS NOT NULL AND version_transcripcion > 0
            AND configuracion_sha256 IS NOT NULL
            AND configuracion_sha256 ~ '^[0-9A-F]{64}$'
        ))
    ),
    -- Los datos de detalle deben coincidir con tiene_detalle.
    CONSTRAINT ck_metrica_presencia_detalle CHECK (
        (tiene_detalle AND es_definitivo IS NOT NULL AND cobertura_completa IS NOT NULL
            AND palabras_con_tiempo IS NOT NULL AND pausas_normales IS NOT NULL
            AND pausas_prolongadas IS NOT NULL AND pausa_maxima_segundos IS NOT NULL)
        OR (NOT tiene_detalle AND texto_analizado IS NULL AND configuracion_aplicada IS NULL
            AND es_definitivo IS NULL AND cobertura_completa IS NULL
            AND duracion_sesion_segundos IS NULL AND tiempo_reconocido_segundos IS NULL
            AND palabras_por_minuto_habla IS NULL AND palabras_con_tiempo IS NULL
            AND pausas_normales IS NULL AND pausas_prolongadas IS NULL
            AND pausa_maxima_segundos IS NULL AND observaciones IS NULL)
    )
);
CREATE TABLE metrica_muletilla (
    id_metrica integer NOT NULL REFERENCES metrica_sesion(id_metrica_detalle) ON DELETE CASCADE,
    numero integer NOT NULL CHECK (numero > 0),
    expresion text NOT NULL,
    indice_palabra integer,
    segundo double precision,
    fin_segundo double precision,
    PRIMARY KEY (id_metrica, numero)
);
CREATE TABLE metrica_pausa (
    id_metrica integer NOT NULL REFERENCES metrica_sesion(id_metrica_detalle) ON DELETE CASCADE,
    numero integer NOT NULL CHECK (numero > 0),
    inicio_segundos double precision NOT NULL,
    fin_segundos double precision NOT NULL,
    prolongada boolean NOT NULL,
    PRIMARY KEY (id_metrica, numero)
);
CREATE TABLE rubrica_evaluacion (
    id_rubrica integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre varchar(150) NOT NULL,
    descripcion text,
    modalidad varchar(10) NOT NULL UNIQUE CHECK (modalidad IN ('Libre', 'Guiada')),
    estado boolean NOT NULL DEFAULT true,
    fecha_creacion timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE rubrica_criterio (
    id_rubrica integer NOT NULL REFERENCES rubrica_evaluacion(id_rubrica) ON DELETE RESTRICT,
    id_criterio integer GENERATED BY DEFAULT AS IDENTITY,
    peso numeric(5,2) NOT NULL CHECK (peso > 0 AND peso <= 100),
    orden integer NOT NULL CHECK (orden > 0),
    nombre varchar(120) NOT NULL,
    descripcion text,
    estado boolean NOT NULL DEFAULT true,
    PRIMARY KEY (id_rubrica, id_criterio),
    UNIQUE (id_criterio),
    UNIQUE (id_rubrica, orden)
);
CREATE TABLE evaluacion (
    id_evaluacion integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_sesion integer NOT NULL REFERENCES sesion(id_sesion) ON DELETE CASCADE,
    id_rubrica integer NOT NULL REFERENCES rubrica_evaluacion(id_rubrica) ON DELETE RESTRICT,
    calificacion_general numeric(5,2) NOT NULL
        CHECK (calificacion_general BETWEEN 0 AND 100),
    fecha_evaluacion timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
    id_transcripcion_fuente integer,
    version_transcripcion_fuente bigint,
    UNIQUE (id_evaluacion, id_rubrica)
);
CREATE TABLE resultado_criterio (
    id_resultado_criterio integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_evaluacion integer NOT NULL REFERENCES evaluacion(id_evaluacion) ON DELETE CASCADE,
    id_criterio integer NOT NULL,
    calificacion numeric(5,2) NOT NULL CHECK (calificacion BETWEEN 0 AND 100),
    observacion text,
    nombre_criterio varchar(120) NOT NULL,
    descripcion_criterio text,
    peso_criterio numeric(5,2) NOT NULL,
    orden_criterio integer NOT NULL,
    UNIQUE (id_evaluacion, id_criterio)
);
CREATE TABLE analisis_semantico (
    id_transcripcion integer NOT NULL REFERENCES transcripcion(id_transcripcion) ON DELETE CASCADE,
    huella varchar(64) NOT NULL CHECK (huella ~ '^[a-f0-9]{64}$'),
    resultado jsonb NOT NULL CHECK (jsonb_typeof(resultado) = 'object'),
    fecha_analisis timestamptz NOT NULL DEFAULT clock_timestamp(),
    PRIMARY KEY (id_transcripcion, huella)
);
-- Tabla adicional para demostrar el disparador AFTER; no es tabla del sistema.
CREATE SCHEMA demostracion;
CREATE TABLE demostracion.bitacora_sesion (
    id_evento bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_sesion integer NOT NULL,
    estado_anterior varchar(15) NOT NULL,
    estado_nuevo varchar(15) NOT NULL,
    fecha_evento timestamptz NOT NULL DEFAULT clock_timestamp()
);
COMMIT;
-- DATOS DE EJEMPLO: filas ficticias para ejecutar las consultas.
INSERT INTO usuario
    (nombre,apellido,correo,fecha_nacimiento,contrasena_hash,objetivo_personal)
VALUES
    ('Ana','Rios','ana.demo@example.test','1998-04-12','hash-demo-no-utilizable','Hablar con claridad'),
    ('Bruno','Vega','bruno.demo@example.test','2001-09-03','hash-demo-no-utilizable','Organizar ideas'),
    ('Carla','Lopez','carla.demo@example.test','1999-01-22','hash-demo-no-utilizable',NULL);
INSERT INTO exposicion(id_usuario,titulo,descripcion,objetivo,modalidad,tiempo_objetivo_minutos)
VALUES
    (1,'Guiada demo','Exposicion guiada de ejemplo','Explicar energia solar','Guiada',5),
    (1,'Libre demo','Exposicion libre de ejemplo',NULL,'Libre',3),
    (2,'Guiada Bruno','Otra exposicion guiada','Presentar un proyecto','Guiada',6);
INSERT INTO rubrica_evaluacion (nombre,descripcion,modalidad) VALUES
    (U&'Exposici\00F3n libre',U&'R\00FAbrica predeterminada para exposiciones libres.','Libre'),
    (U&'Exposici\00F3n guiada',U&'R\00FAbrica predeterminada para exposiciones guiadas.','Guiada');
INSERT INTO rubrica_criterio(id_rubrica,peso,orden,nombre,descripcion) VALUES
    (1,50,1,'Claridad','Expresa las ideas de forma comprensible.'),
    (1,50,2,'Coherencia',U&'Relaciona las ideas de forma l\00F3gica.'),
    (2,50,1,'Claridad','Expresa las ideas de forma comprensible.'),
    (2,50,2,'Objetivos',U&'Aborda los objetivos de la exposici\00F3n seg\00FAn la evidencia.');
-- Dos sesiones abiertas de Ana en exposiciones diferentes.
INSERT INTO sesion
    (id_exposicion,fecha_inicio,estado,duracion_activa,tramo_activo_desde,
     ultima_actividad,id_instancia,version,duracion_exacta)
VALUES
    (1,CURRENT_TIMESTAMP,'EnCurso',interval '0',CURRENT_TIMESTAMP,CURRENT_TIMESTAMP,'10000000-0000-0000-0000-000000000001'::uuid,0,true),
    (2,CURRENT_TIMESTAMP,'EnCurso',interval '0',CURRENT_TIMESTAMP,CURRENT_TIMESTAMP,'10000000-0000-0000-0000-000000000002'::uuid,0,true);
INSERT INTO grabacion(id_sesion,ruta_archivo,duracion_segundos)
VALUES (1,'demo/audio/ana.wav',4.0);
INSERT INTO transcripcion
    (id_sesion,texto_completo,id_grabacion,audio_sha256,motor,modelo,idioma,estado,version,duracion_audio_segundos)
VALUES (1,'La energia solar transforma la luz en electricidad.',1,
        repeat('A',64),'MotorDemo','ModeloDemo','es','Completada',1,4.0);
INSERT INTO segmento_transcripcion(id_transcripcion,numero,texto,inicio_segundos,fin_segundos,confianza)
VALUES
    (1,1,'La energia solar',0.0,1.8,0.96),
    (1,2,'transforma la luz en electricidad.',1.8,4.0,0.94);
INSERT INTO metrica_sesion
    (id_sesion,segundo_inicio,segundo_fin,palabras_por_minuto,cantidad_palabras,
     cantidad_muletillas,cantidad_pausas,duracion_pausas_segundos,id_transcripcion,
     version_transcripcion,configuracion_sha256,version_analisis,tiene_detalle,
     texto_analizado,configuracion_aplicada,es_definitivo,cobertura_completa,
     duracion_sesion_segundos,tiempo_reconocido_segundos,palabras_por_minuto_habla,
     palabras_con_tiempo,pausas_normales,pausas_prolongadas,pausa_maxima_segundos,observaciones)
VALUES (1,0,4,90,7,1,1,0.4,1,1,repeat('B',64),1,true,
        'La energia solar transforma la luz en electricidad.','config-demo',true,true,
        4,3.6,90,7,1,0,0.4,'Metrica ficticia para la entrega');
INSERT INTO metrica_muletilla(id_metrica,numero,expresion,indice_palabra,segundo,fin_segundo)
VALUES (1,1,'eh',4,2.1,2.3);
INSERT INTO metrica_pausa(id_metrica,numero,inicio_segundos,fin_segundos,prolongada)
VALUES (1,1,2.4,2.8,false);
INSERT INTO analisis_semantico(id_transcripcion,huella,resultado) VALUES
    (1,repeat('a',64),'{"resumen":"Explica el tema con claridad","puntaje":88}'::jsonb);
-- 1. CONSULTAS CON JOIN
-- JOIN de tres tablas. Pregunta: Que sesiones ha realizado cada usuario y para que exposicion?
-- Cada fila representa una combinacion usuario-exposicion-sesion.
SELECT u.nombre,u.apellido,e.titulo,s.id_sesion,s.estado
FROM usuario u
JOIN exposicion e USING (id_usuario)
JOIN sesion s USING (id_exposicion)
ORDER BY u.apellido,e.titulo,s.id_sesion;
-- LEFT JOIN. Pregunta: Que exposiciones tiene cada cuenta, incluso quien no tiene ninguna?
-- se creó para mostrar todas las cuentas y las exposiciones que tiene cada una, 
-- incluso las cuentas que aún no han creado ninguna exposición.
SELECT u.correo,e.id_exposicion,e.titulo
FROM usuario u
LEFT JOIN exposicion e ON e.id_usuario=u.id_usuario
-- LEFT JOIN con filtro de tabla derecha en ON. Conserva a todo usuario; solo
-- adjunta exposiciones Guiadas. Cada fila es un usuario y una Guiada o NULL.
SELECT u.correo,e.titulo AS exposicion_guiada
FROM usuario u
LEFT JOIN exposicion e
  ON e.id_usuario=u.id_usuario AND e.modalidad='Guiada'
-- Pregunta: Que metricas y detecciones se registraron en la sesion Guiada?
-- Cada fila es una metrica; los conteos muestran muletillas y pausas asociadas.
SELECT s.id_sesion,m.id_metrica,m.tiene_detalle,m.cantidad_palabras,
       m.palabras_por_minuto,m.texto_analizado,m.es_definitivo,
       (SELECT count(*) FROM metrica_muletilla mm WHERE mm.id_metrica=m.id_metrica) AS muletillas,
       (SELECT count(*) FROM metrica_pausa mp WHERE mp.id_metrica=m.id_metrica) AS pausas
FROM exposicion e JOIN sesion s USING (id_exposicion)
JOIN metrica_sesion m USING (id_sesion)
WHERE e.titulo='Guiada demo';
---------------------------------------------------------------------------------------
-- 2. NORMALIZACION
---------------------------------------------------------------------------------------
-- Al separar las pausas en metrica_pausa, quitamos la dependencia parcial de los datos de cada pausa 
-- respecto a solo id_metrica dentro de la clave compuesta (id_metrica, numero)
-- En segmento_transcripcion no repetimos el texto completo de la transcripción en cada segmento; 
-- guardamos id_transcripcion y solo el texto de ese fragmento. Así evitamos duplicar texto.
-- En resultado_criterio no repetimos los datos de la evaluación; guardamos id_evaluacion y 
-- vinculamos cada resultado con ella. Así evitamos duplicar información de la evaluación.
-- En metrica_sesion no repetimos los datos de la sesión; guardamos id_sesion y consultamos 
-- la sesión relacionada mediante esa clave. Así evitamos duplicar fechas y estado.
-- En metrica_pausa, cada pausa guarda solo id_metrica para vincularse con su métrica. 
-- No repetimos los conteos ni otros datos generales de la métrica en cada pausa.
-- no esta de todas normalizada en la cuarta ya que metrica sesion no la cumple tenemos algunas
-- id_transcripcion → id_sesion

-- Quitamos la dependencia transitiva del usuario en la sesión: 
-- id_usuario → id_exposicion → id_sesion
-- el usuario se obtiene a través de la exposición.
-- En evaluacion no repetimos el nombre ni la modalidad de la rúbrica. Se obtienen mediante id_rubrica:
-- id_evaluacion → id_rubrica → datos de la rúbrica
-- Así, si cambia la descripción de la rúbrica, no hay que actualizar cada evaluación. 
-- En resultado_criterio no guardamos el nombre del usuario que recibió la evaluación. 
-- Se obtiene desde id_evaluacion y la sesión asociada:
-- id_resultado_criterio → id_evaluacion → id_sesion → usuario

-- ============================================================================
-- 3. PROCEDIMIENTOS DE NEGOCIO
-- PROCEDURES: llamadas explicitas por negocio;
-- ============================================================================
-- Cambia una sesión EnCurso a Pausada, acumula el tiempo transcurrido y actualiza su actividad 
CREATE PROCEDURE pausar_sesion(p_id_sesion integer)
AS $$
DECLARE
    v_ahora timestamp := timezone('UTC', clock_timestamp());
BEGIN
    UPDATE sesion
    SET estado = 'Pausada',
        duracion_activa = COALESCE(duracion_activa, interval '0') + (v_ahora - tramo_activo_desde),
        tramo_activo_desde = NULL,
        ultima_actividad = v_ahora,
        version = version + 1
    WHERE id_sesion = p_id_sesion AND estado = 'EnCurso';
    IF NOT FOUND THEN
        RAISE EXCEPTION 'La sesion no existe o no esta EnCurso.';
    END IF;
END;
$$ LANGUAGE plpgsql;

--- finalizar_sesion: recibe el identificador de una sesión. 
-- Si está EnCurso o Pausada, la marca como Finalizada, registra la fecha de fin y actualiza la duración. 
-- Si no existe o ya está cerrada, genera un error.
CREATE PROCEDURE finalizar_sesion(p_id_sesion integer)
AS $$
DECLARE v_fin timestamp := timezone('UTC', clock_timestamp());
BEGIN
    UPDATE sesion
    SET estado = 'Finalizada', fecha_fin = v_fin,
        duracion_activa = COALESCE(duracion_activa, interval '0') +
            CASE WHEN estado = 'EnCurso' THEN v_fin - tramo_activo_desde ELSE interval '0' END,
        tramo_activo_desde = NULL, 
		ultima_actividad = v_fin,
        version = version + 1, 
		duracion_exacta = true
    WHERE id_sesion = p_id_sesion AND estado IN ('EnCurso', 'Pausada');

    IF NOT FOUND THEN
        RAISE EXCEPTION 'La sesion no existe o no esta abierta.';
    END IF;
END;
$$ LANGUAGE plpgsql;

-- Prueba pausar y finalizar una sesion existente.
DO $$
DECLARE
    p_id_sesion integer;
BEGIN
    SELECT s.id_sesion INTO p_id_sesion
    FROM sesion s
    JOIN exposicion e USING (id_exposicion)
    WHERE e.titulo = 'Libre demo' AND s.estado = 'EnCurso'
    ORDER BY s.id_sesion
    LIMIT 1;
    CALL pausar_sesion(p_id_sesion);
    RAISE NOTICE 'Sesion % pausada', p_id_sesion;
    CALL finalizar_sesion(p_id_sesion);
    RAISE NOTICE 'Sesion % finalizada', p_id_sesion;
END;
$$;


-- Prueba el error esperado al intentar pausar una sesion inexistente.
DO $$
BEGIN
    CALL pausar_sesion(-1);
    RAISE EXCEPTION 'La llamada invalida no fue rechazada.';
EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'La sesion no existe o no esta EnCurso.' THEN
        RAISE NOTICE 'Fallo esperado: %', SQLERRM;
    ELSE
        RAISE;
    END IF;
END;
$$;


-- ============================================================================
-- 4. DISPARADORES 
-- ============================================================================

-- proteger la integridad de la evaluación: impide borrar un resultado individual 
-- mientras su evaluación siga guardada. Si se elimina la evaluación completa, 
-- sus resultados sí pueden eliminarse en cascada.

CREATE FUNCTION proteger_calificacion() RETURNS trigger AS $$
BEGIN
    IF TG_OP = 'UPDATE' THEN
		
        IF NEW IS DISTINCT FROM OLD THEN
            RAISE EXCEPTION 'La calificacion guardada es inmutable';
        END IF;
        RETURN NEW;
    END IF;
	-- no permite borrar la evaluación mientras exista la sesión asociada
    IF TG_TABLE_NAME = 'evaluacion' THEN
        IF EXISTS (SELECT 1 FROM sesion WHERE id_sesion = OLD.id_sesion) THEN
            RAISE EXCEPTION 'No se puede eliminar una calificacion guardada directamente';
        END IF;
    ELSIF EXISTS (SELECT 1 FROM evaluacion WHERE id_evaluacion = OLD.id_evaluacion) THEN
        RAISE EXCEPTION 'No se puede eliminar un resultado guardado directamente';
    END IF;
    RETURN OLD;
END;
$$ LANGUAGE plpgsql;
CREATE TRIGGER proteger_calificacion_guardada
BEFORE UPDATE OR DELETE ON evaluacion
FOR EACH ROW
EXECUTE FUNCTION proteger_calificacion();
CREATE TRIGGER proteger_resultado_guardado
BEFORE UPDATE OR DELETE ON resultado_criterio
FOR EACH ROW
EXECUTE FUNCTION proteger_calificacion();

-- Comprueba que los triggers bloqueen la actualización y el borrado directos.
DO $$
BEGIN
    BEGIN
        UPDATE evaluacion
        SET calificacion_general = calificacion_general + 1
        WHERE id_evaluacion = 1;

        RAISE EXCEPTION 'No se bloqueo la actualizacion de evaluacion.';
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM = 'La calificacion guardada es inmutable' THEN
            RAISE NOTICE 'Actualizacion de evaluacion bloqueada.';
        ELSE
            RAISE;
        END IF;
    END;

    BEGIN
        DELETE FROM evaluacion WHERE id_evaluacion = 1;

        RAISE EXCEPTION 'No se bloqueo el borrado de evaluacion.';
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM = 'No se puede eliminar una calificacion guardada directamente' THEN
            RAISE NOTICE 'Borrado de evaluacion bloqueado.';
        ELSE
            RAISE;
        END IF;
    END;

    BEGIN
        UPDATE resultado_criterio
        SET calificacion = calificacion + 1
        WHERE id_resultado_criterio = 1;

        RAISE EXCEPTION 'No se bloqueo la actualizacion del resultado.';
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM = 'La calificacion guardada es inmutable' THEN
            RAISE NOTICE 'Actualizacion de resultado bloqueada.';
        ELSE
            RAISE;
        END IF;
    END;

    BEGIN
        DELETE FROM resultado_criterio
        WHERE id_resultado_criterio = 1;

        RAISE EXCEPTION 'No se bloqueo el borrado del resultado.';
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM = 'No se puede eliminar un resultado guardado directamente' THEN
            RAISE NOTICE 'Borrado de resultado bloqueado.';
        ELSE
            RAISE;
        END IF;
    END;
END;
$$;

-- Compara el valor nuevo con el anterior y, si cambió, busca sesiones de esa exposición. 
-- Si encuentra alguna, lanza un error y cancela el cambio
-- Si no cambió la modalidad o todavía no hay sesiones, permite la actualización.
CREATE FUNCTION validar_cambio_modalidad_exposicion() RETURNS trigger AS $$
BEGIN
    IF NEW.modalidad IS DISTINCT FROM OLD.modalidad
       AND EXISTS (
           SELECT 1
           FROM sesion
           WHERE id_exposicion = OLD.id_exposicion
       ) THEN
        RAISE EXCEPTION
            'No se puede cambiar la modalidad a % porque la exposicion ya tiene sesiones', NEW.modalidad;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;
CREATE TRIGGER trg_validar_cambio_modalidad_exposicion
BEFORE UPDATE OF modalidad ON exposicion
FOR EACH ROW
EXECUTE FUNCTION validar_cambio_modalidad_exposicion();

-- BEFORE esperado: cambiar modalidad tras crear una sesion se rechaza. El
-- manejador muestra el mensaje del trigger y relanza cualquier fallo distinto.

DO $$
DECLARE p_id_exposicion integer;
BEGIN
    SELECT e.id_exposicion INTO p_id_exposicion FROM exposicion e
    WHERE e.titulo='Guiada demo';
    BEGIN
        UPDATE exposicion SET modalidad='Libre',objetivo=NULL
        WHERE id_exposicion=p_id_exposicion;
        RAISE EXCEPTION 'El BEFORE no rechazo el cambio de modalidad invalido.';
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE 'No se puede cambiar la modalidad%' THEN
            RAISE NOTICE 'Fallo esperado del BEFORE: %',SQLERRM;
        ELSE
            RAISE;
        END IF;
    END;
END;
$$;

-- El instalador no tiene un AFTER con efecto consultable. Esta bitacora vive en
-- un esquema exclusivamente demostrativo: es una tabla adicional, no del sistema.
-- Se hizo para registrar automáticamente cada cambio real de estado de una sesión. 
-- El trigger guarda en demostracion.bitacora_sesion el ID de la sesión, el estado anterior 
-- y el nuevo, para dejar un historial consultable.
CREATE FUNCTION demostracion.registrar_cambio_estado_sesion() RETURNS trigger AS $$
BEGIN
    IF NEW.estado IS DISTINCT FROM OLD.estado THEN
        INSERT INTO demostracion.bitacora_sesion(id_sesion,estado_anterior,estado_nuevo)
        VALUES (NEW.id_sesion,OLD.estado,NEW.estado);
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;
CREATE TRIGGER demostracion_bitacora_estado_sesion
AFTER UPDATE OF estado ON sesion
FOR EACH ROW
EXECUTE FUNCTION demostracion.registrar_cambio_estado_sesion();

-- Al pausar la sesión, el trigger debería guardar en la bitácora la transición de EnCurso a Pausada.
DO $$
DECLARE
    v_ahora timestamp := timezone('UTC', clock_timestamp());
    v_id_sesion integer;
BEGIN
    INSERT INTO sesion (
        id_exposicion, fecha_inicio, tramo_activo_desde,
        ultima_actividad, id_instancia
    )
    VALUES ( 1, v_ahora, v_ahora, v_ahora,'40000000-0000-0000-0000-000000000001'::uuid )
    RETURNING id_sesion INTO v_id_sesion;

    CALL pausar_sesion(v_id_sesion);
END;
$$;

SELECT id_sesion, estado_anterior, estado_nuevo, fecha_evento
FROM demostracion.bitacora_sesion

-- ============================================================================
-- 5. TRANSACCIONES 
-- ============================================================================
-- Caso COMMIT: el objetivo personal queda persistido.
BEGIN;
UPDATE usuario 
SET objetivo_personal='Cambio confirmado' 
WHERE correo='carla.demo@example.test';
COMMIT;

SELECT correo,objetivo_personal 
FROM usuario 
WHERE correo='carla.demo@example.test';

-- Caso ROLLBACK: el valor temporal no queda guardado.
BEGIN;
UPDATE usuario 
SET objetivo_personal='Este cambio se revierte' 
WHERE correo='carla.demo@example.test';
ROLLBACK;

SELECT correo,objetivo_personal 
FROM usuario 

WHERE correo='carla.demo@example.test';


-- Caso ROLLBACK TO SAVEPOINT: se conserva la sentencia anterior al punto y se
-- revierte la posterior; COMMIT guarda el primer valor.

BEGIN;
UPDATE usuario 
SET objetivo_personal='Valor previo al savepoint' 
WHERE correo='carla.demo@example.test';
SAVEPOINT antes_del_cambio_temporal;
UPDATE usuario 
SET objetivo_personal='Valor temporal' 
WHERE correo='carla.demo@example.test';
ROLLBACK TO SAVEPOINT antes_del_cambio_temporal;
COMMIT;

SELECT correo,objetivo_personal 
FROM usuario 
WHERE correo='carla.demo@example.test';