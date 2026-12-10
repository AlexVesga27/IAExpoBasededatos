# IAExpo

IAExpo es una aplicación de escritorio para practicar exposiciones orales y recibir análisis y evaluación con inteligencia artificial. Permite practicar en modalidad libre o guiada, consultar la transcripción y revisar métricas de voz como el ritmo, las pausas y las muletillas.

**Autor:** Alex Vesga  
**Programa:** Ingeniería de Sistemas  
**Universidad:** Universidad Popular del Cesar  
**Entrega:** Tercer corte de Bases de Datos

## Tecnologías

- **C# y Windows Forms** para la aplicación de escritorio.
- **PostgreSQL** para almacenar las prácticas y sus resultados.
- **Draw.io** para el modelo entidad-relación en notación Chen.
- **dbdiagram.io y DBML** para el modelo relacional.

## Modelo de datos

El esquema de IAExpo tiene **14 tablas**. Una exposición puede tener varias sesiones. Cada sesión representa un intento de práctica y permite vincular el audio, la transcripción, las métricas y la evaluación.

| Área | Tablas |
| --- | --- |
| Cuentas y exposiciones | `usuario`, `exposicion` |
| Práctica y audio | `sesion`, `grabacion` |
| Transcripción | `transcripcion`, `segmento_transcripcion` |
| Métricas de voz | `metrica_sesion`, `metrica_muletilla`, `metrica_pausa` |
| Rúbricas y evaluación | `rubrica_evaluacion`, `rubrica_criterio`, `evaluacion`, `resultado_criterio` |
| Análisis del contenido | `analisis_semantico` |

En la modalidad **Libre**, el objetivo de la exposición debe ser `NULL`. En la modalidad **Guiada**, es opcional y, si se informa, debe contener texto. El detalle del análisis está integrado en `metrica_sesion`. PostgreSQL exige que la métrica tenga detalle antes de permitir filas de pausas o muletillas asociadas.

## Archivos de la entrega

| Archivo | Contenido |
| --- | --- |
| `IAExpo.sql` | Instalador de la base de datos de la aplicación. |
| `IAExpo_TerceraEntrega.sql` | Guion autónomo para instalar el esquema y demostrar los criterios de la entrega. |
| `IAExpo_TerceraEntrega_Chen.drawio` | Modelo conceptual de las 14 entidades en notación Chen. |
| `IAExpo_Modelo_Relacional.dbml` | Modelo relacional para abrir en dbdiagram.io. |

## Ejecutar la demostración

1. Crea una base PostgreSQL vacía para la sustentación, por ejemplo `iaexpo_demo`.
2. Abre `IAExpo_TerceraEntrega.sql` en el editor SQL de esa base y ejecútalo completo, una sola vez. Este archivo incluye la instalación del esquema.
3. Revisa los resultados de los `SELECT` y los mensajes `NOTICE`. Los errores esperados del procedimiento y del disparador se capturan para que la demostración continúe.

El guion crea **14 tablas del sistema** y una tabla adicional, `demostracion.bitacora_sesion`, para consultar el efecto del disparador `AFTER`.

## Qué mostrar en la sustentación

| Criterio | Demostración |
| --- | --- |
| Consultas con `JOIN` | Cuatro preguntas de negocio. Una une usuarios, exposiciones y sesiones. Otra conserva con `LEFT JOIN` a Carla, que no tiene exposiciones. Una tercera filtra las exposiciones guiadas en el `ON` para conservar las cuentas sin coincidencia. La cuarta muestra métricas, pausas y muletillas. |
| Normalización | El SQL documenta las claves candidatas, dependencias funcionales y la revisión de 3FN y FNBC. `sesion` obtiene el propietario desde `exposicion`. En `evaluacion` se documenta el posible incumplimiento si la regla de negocio implica que `id_sesion` determina siempre `id_rubrica`. |
| Procedimientos | `iniciar_sesion` y `finalizar_sesion` se ejecutan con `CALL`. La prueba con una exposición inexistente muestra el mensaje de `RAISE EXCEPTION`. |
| Disparadores | El `BEFORE` rechaza cambiar la modalidad de una exposición que ya tiene sesiones. El `AFTER` registra el cierre de una sesión en la bitácora. Ambos se ejecutan por fila. |
| Transacciones | `COMMIT` confirma el objetivo personal de Carla. `ROLLBACK` conserva el valor anterior. `ROLLBACK TO SAVEPOINT` revierte el cambio posterior al punto de guardado, y el `COMMIT` final conserva el cambio previo. |
| Concurrencia | Si dos conexiones intentan finalizar la misma sesión, el `UPDATE` bloquea la fila. Con `READ COMMITTED`, la segunda espera y vuelve a comprobar el estado. Si la primera confirmó el cierre, la segunda ya no encuentra una sesión abierta que pueda finalizar. |

## Uso de IA y verificación

Se usó IA como apoyo para redactar la documentación, organizar el guion y revisar la correspondencia entre el SQL y los diagramas. Se hizo una revisión estática de las tablas, claves, consultas y ejemplos. Los resultados de la demostración se deben comprobar al ejecutar el guion en PostgreSQL.
