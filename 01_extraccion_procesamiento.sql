-- Visualizacion del Dataset --
SELECT COUNT(*) FROM credit_clients;
SELECT * FROM credit_clients LIMIT 10;

-- EXPLORAR LA CALIDAD DE LOS DATOS ANTES DE ANALIZAR ***

-- Validamos los datos del nivel de estudios 
SELECT education, COUNT(*)
FROM credit_clients
GROUP BY education
ORDER BY education;
/*  1 = Posgrado
	2 = Universidad 
	3 = Prepa
	4 = Otros
	0, 5 y 6 = Sin categoria oficial */

-- Caida o  no en mora 
SELECT default_payment_next_month, COUNT(*) 
FROM credit_clients 
GROUP BY default_payment_next_month;
/*	0 = no
	1 = si */

-- Estado civil 
SELECT marriage, COUNT(*) 
FROM credit_clients 
GROUP BY marriage
ORDER BY marriage;
/*	1 = casados 
	2 = solteros 
	3 = otros 
	0 = si categoria */ 

-- Sexo
SELECT sex, COUNT(*)
FROM credit_clients
GROUP BY sex
ORDER BY sex;
/*	1 = hombre 
	2 = mujer */ 

-- Resumen numerico de edad y limite de credito 
SELECT
	MIN(age) AS edad_min,
	MAX(age) AS edad_max,
	ROUND(AVG(age),1) AS edad_promedio,
	MIN(limit_bal) AS limite_min,
	MAX(limit_bal) AS limite_max,
	ROUND(AVG(limit_bal),0) AS limite_promedio
FROM credit_clients;

-- Validamos si tenemos datos nulos (NULL) o vacios 
SELECT 
    COUNT(*) FILTER (WHERE limit_bal IS NULL) AS nulos_limit,
    COUNT(*) FILTER (WHERE age IS NULL) AS nulos_age,
    COUNT(*) FILTER (WHERE pay_0 IS NULL) AS nulos_pay0,
    COUNT(*) FILTER (WHERE default_payment_next_month IS NULL) AS nulos_target
FROM credit_clients;
--dataset limpio, no hay que rellenar nada.

-- DESPIVOTAR (pasamos de formato acncho a largo)
CREATE OR REPLACE VIEW mora_mensual AS 
SELECT id, 1 AS mes_orden, pay_6 AS estatus_pago FROM credit_clients -- septiembre
UNION ALL
SELECT id, 2, pay_5 FROM credit_clients -- agosto 
UNION ALL
SELECT id, 3, pay_4 FROM credit_clients -- julio 
UNION ALL
SELECT id, 4, pay_3 FROM credit_clients --junio
UNION ALL
SELECT id, 5, pay_2 FROM credit_clients -- mayo
UNION ALL
SELECT id, 6, pay_0 FROM credit_clients; -- abril
-- validamos 
SELECT * FROM mora_mensual ORDER BY id, mes_orden LIMIT 12;

/* Creamos los buckets 
-2, -1 y 0 = Al corriente 
1 = 1 mes de atraso de 0 a 29 dias 
2 = 2 meses de atraso de 30 a 59 dias
3 = 3 meses de atraso de 60 a 89 dias 
+ 90 dias 
*/

CREATE OR REPLACE VIEW mora_bucket AS
SELECT 
	id,
	mes_orden,
	estatus_pago,
	CASE
		WHEN estatus_pago <= 0  THEN 'Al corriente'
		WHEN estatus_pago = 1 THEN '1-29 dias'
		WHEN estatus_pago = 2 THEN '30-59 dias'
		WHEN estatus_pago = 3 THEN '60-89 dias'
		ELSE '90+ dias'
	END AS bucket
FROM mora_mensual;

SELECT * FROM mora_bucket ORDER BY  id, mes_orden LIMIT 12;

--***********************************************************************************--
       -- comparar el bucket de cada mes contra el bucket del mes anterior--

CREATE OR REPLACE VIEW mora_transiciones AS
SELECT
	id,
	mes_orden,
	bucket AS bucket_actual,
	LAG(bucket) OVER (PARTITION BY id ORDER BY mes_orden) AS bucket_anterior 
FROM mora_bucket;

/*
LAG tráeme el valor de esta columna, pero de la fila anterior
OVER agregas información calculada sobre una "ventana" de filas relacionadas
PARTITION BI es para no mezclar clientes se respeta el id 
El primer mes de cada cliente (mes_orden = 1) no tiene mes anterior, así que su bucket_anterior saldrá en NULL — es esperado, no es error.
*/ 

-- Roll Rate y el Cure Rate
SELECT * FROM mora_transiciones ORDER BY id, mes_orden  LIMIT 12;


-- matriz de transición completa con porcentajes
SELECT 
	bucket_anterior,
	bucket_actual,
	COUNT(*) AS clientes,
	ROUND (100.0 * COUNT(*) / SUM(COUNT(*)) OVER (PARTITION BY bucket_anterior), 1) AS porcentaje
FROM mora_transiciones
WHERE bucket_anterior IS NOT NULL
GROUP BY bucket_anterior, bucket_actual
ORDER BY bucket_anterior, bucket_actual;

/* 
- Primero, una validación: total 150 mil clientes ya que 30 mil x 5 transacciones c/u cuadra 
- El 93.9% de cuentas al corriente se mantienen al corriente, aqui debemos validar el 6.1% que entran en mora
- bucket "1-29 días" casi no tiene casos (34 en total) y su 100% es sospechoso

este dataset el valor "1" (un mes de atraso) es raro; los clientes suelen saltar directo de 0 a 2. Es una peculiaridad de cómo se generó el dataset
*/

-- PIVOTAR 
-- ROLL RATE 

SELECT 
    bucket_anterior,
    COUNT(*) AS total_cuentas,
    ROUND(100.0 * COUNT(*) FILTER (WHERE bucket_actual = 'Al corriente') / COUNT(*), 1) AS pct_al_corriente,
    ROUND(100.0 * COUNT(*) FILTER (WHERE bucket_actual = '1-29 dias') / COUNT(*), 1) AS pct_1_29,
    ROUND(100.0 * COUNT(*) FILTER (WHERE bucket_actual = '30-59 dias') / COUNT(*), 1) AS pct_30_59,
    ROUND(100.0 * COUNT(*) FILTER (WHERE bucket_actual = '60-89 dias') / COUNT(*), 1) AS pct_60_89,
    ROUND(100.0 * COUNT(*) FILTER (WHERE bucket_actual = '90+ dias') / COUNT(*), 1) AS pct_90_mas
FROM mora_transiciones
WHERE bucket_anterior IS NOT NULL
GROUP BY bucket_anterior
ORDER BY 
    CASE bucket_anterior
        WHEN 'Al corriente' THEN 1
        WHEN '1-29 dias' THEN 2
        WHEN '30-59 dias' THEN 3
        WHEN '60-89 dias' THEN 4
        WHEN '90+ dias' THEN 5
    END;

-- ¿el roll rate cambia según el límite de crédito del cliente?

SELECT 
    CASE 
        WHEN c.limit_bal < 50000 THEN 'Bajo (<50k)'
        WHEN c.limit_bal < 150000 THEN 'Medio (50k-150k)'
        ELSE 'Alto (150k+)'
    END AS segmento_limite,
    COUNT(*) AS total_al_corriente,
    ROUND(100.0 * COUNT(*) FILTER (WHERE t.bucket_actual != 'Al corriente') / COUNT(*), 1) AS pct_roll_a_mora
FROM mora_transiciones t
JOIN credit_clients c ON c.id = t.id
WHERE t.bucket_anterior = 'Al corriente'
GROUP BY segmento_limite
ORDER BY segmento_limite;
-- a menor límite de crédito, mayor probabilidad de caer en mora.