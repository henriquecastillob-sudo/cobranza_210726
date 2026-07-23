Análisis y Predicción de Mora en Cartera de Crédito — Cobranza 2026

Proyecto end-to-end de análisis de cobranza: extracción y procesamiento en SQL, análisis y modelado predictivo en Python, y visualización ejecutiva en Power BI. Construido como caso de estudio aplicado a estrategias de cobranza (segmentación de cartera, Roll Rate, Cure Rate y priorización de contacto por riesgo).

Objetivo

Simular el flujo de trabajo de un área de Riesgo/Cobranza: partir de datos crudos de clientes de tarjeta de crédito, entender su comportamiento de pago a través del tiempo, cuantificar el riesgo de migración entre buckets de mora, predecir la probabilidad de default de cada cliente, y entregar los resultados en un dashboard accionable para la toma de decisiones.

Dataset

Default of Credit Card Clients Dataset (UCI Machine Learning Repository / Kaggle) — 30,000 clientes de tarjeta de crédito en Taiwán, con historial de pago de 6 meses, montos de saldo y pago mensuales, datos demográficos, y variable objetivo default payment next month (si el cliente cayó en default al mes siguiente).

Stack técnico

Etapa	Herramientas
Extracción y procesamiento	PostgreSQL 16 (SQL: CTEs, window functions, vistas, pivoteo con FILTER)
Análisis y modelado	Python (pandas, scikit-learn, XGBoost, CatBoost)
Visualización	Power BI Desktop (conexión en vivo a PostgreSQL, DAX)

Pipeline del proyecto

1. SQL — Extracción y procesamiento (01_extraccion_procesamiento.sql)
Carga del dataset a PostgreSQL (credit_clients, 30,000 filas × 25 columnas).
Auditoría de calidad de datos (categorías no documentadas en education y marriage, validación de nulos).
Reestructuración de datos de ancho a largo (UNION ALL) para construir una línea de tiempo de mora por cliente.
Clasificación de estatus de pago en buckets de negocio (Al corriente, 1-29, 30-59, 60-89, 90+ días) con CASE WHEN.
Cálculo de Roll Rate y Cure Rate reales mediante window functions (LAG, PARTITION BY) y pivoteo con FILTER.
Segmentación de Roll Rate por límite de crédito mediante JOIN.

2. Python — EDA y Feature Engineering (01_extraccion.ipynb)
Conexión a PostgreSQL vía SQLAlchemy + psycopg2.
Limpieza de categorías no documentadas.
Variables nuevas: deuda_total, pago_total, ratio_pago, atraso_maximo, atraso_promedio, meses_en_mora, utilizacion_promedio.
Tratamiento de outliers (winsorización con .clip()) en variables derivadas de montos.
Análisis de correlación de variables contra la variable objetivo.

3. Machine Learning
Comparación de 3 modelos de clasificación para predecir probabilidad de default, evaluados con métricas estándar de riesgo crediticio:

Modelo	AUC	KS
Logistic Regression (baseline)	0.712	0.357
XGBoost	0.778	0.429
CatBoost	0.780	0.433

Ambos modelos de árboles superan el umbral de KS > 0.40 considerado "listo para producción" en la industria de riesgo crediticio.

4. Power BI — Dashboard ejecutivo (dashboard_cobranza.pbix)

Conexión en vivo a PostgreSQL (tablas y vistas de SQL + resultados del modelo). Incluye:

Matriz de transición de Roll Rate / Cure Rate por bucket de mora.
Distribución de clientes por segmento de riesgo (Bajo / Medio / Alto) según el modelo CatBoost.
KPIs ejecutivos: total de cartera, tasa de default histórica.
Columnas calculadas en DAX para análisis de transiciones específicas entre buckets.
Hallazgos clave
93.9% de los clientes al corriente se mantienen al corriente al mes siguiente; 6.1% cae en mora — el Roll Rate base de la cartera sana.
El Cure Rate cae drásticamente entre buckets: de 25.3% (recuperación desde 30-59 días) a solo 3.1% (recuperación desde 90+ días).
El bucket de 90+ días es el más "pegajoso": 64.5% de los clientes que llegan ahí se quedan ahí el mes siguiente.
Los clientes con límite de crédito bajo (<50k) tienen un Roll Rate a mora de 11.0%, más del doble que los de límite alto (150k+, 4.4%).
El modelo CatBoost alcanza un KS de 0.433, superando el estándar de la industria para modelos de riesgo en producción.
Cómo reproducirlo
Cargar UCI_Credit_Card.csv a PostgreSQL y ejecutar 01_extraccion_procesamiento.sql.
Crear entorno virtual e instalar dependencias: pandas, numpy, sqlalchemy, psycopg2-binary, scikit-learn, xgboost, catboost, matplotlib, seaborn, jupyter.
Ejecutar 01_extraccion.ipynb de principio a fin.
Abrir dashboard_cobranza.pbix en Power BI Desktop y actualizar la conexión a tu base local.

Autor

Enrique Castillo — proyecto construido como caso de estudio aplicado para procesos de selección en analítica de riesgo y cobranza.

