# Paneles fase 1

La resolución del dueño levanta la espera de la sección 9 del plan. Paneles es una función propia de ChatHub; v2 está habilitado tras validar A–G. Los adaptadores viven en `Reports::Panel*`; las fórmulas compartidas de Chatwoot y la ejecución v1 conservan su comportamiento.

## Contrato

El catálogo autenticado `GET /api/v1/accounts/:account_id/saved_report_panels/capabilities` publica fuentes, fechas, tipos, operadores, atributos de la cuenta y límites reales. Solo se ofrecen números, barras y tablas existentes; no comparación, línea, torta ni fuentes comerciales. El editor consume el catálogo.

Una definición declara `schema_version: 2`, zona IANA capturada, metadatos, rango, condiciones y tarjetas. Cada tarjeta declara `filter_scope: panel|custom` y `date_basis: conversation_created|contact_created|event|attribute`, según catálogo. El modo propio reemplaza condiciones y rango completos; el borrador inactivo no se persiste. El eje attribute exige `date_attribute: ca:<key>` de fecha/fecha-hora compatible. Se conserva la atribución actual o de evento del informe original; no se reconstruye histórico de asignaciones.

Condiciones: una por entidad y clave, AND entre campos, multiselección dentro de un campo. `custom_attribute_type` es vacío para conversación, `contact` para campos base de contacto o `conversation_attribute`/`contact_attribute`. IDs son enteros positivos, números y booleanos mantienen su tipo JSON, fechas ISO y presencia usa `values: []`. Recursos ajenos, eliminados o incompatibles se rechazan. Límites: 10 condiciones efectivas, 12 tarjetas, 50 paneles por cuenta y 366 días calendario inclusivos.

Run, preview y export usan `PanelExecutionService`. Los overrides llevan `filters: [{operation: set, ...condición}]` o `{operation: remove, attribute_key, custom_attribute_type}`; remove significa Todos. Ausencia del override recupera el campo guardado. `range` reemplaza el período sin cambiar zona, fecha elegida ni horario. Los cambios de vista permanecen en memoria, nunca viajan en PATCH y desaparecen al recargar. Restablecer recupera cada base independiente.

La ejecución captura un instante común y resuelve días locales con límite final exclusivo, incluido DST. Evento selecciona hechos dentro del período; cohorte selecciona conversaciones por creación y considera sus hechos disponibles sin segundo corte. Conteos y series usan la misma población. Cero medido es cero; duraciones sin muestras son nulas. Cada resultado incluye estado, unidad, muestras, contexto, fecha, rango, zona y advertencias. Una tarjeta inválida o con error SQL no conserva su cifra anterior ni bloquea las demás; reintentar solo calcula la tarjeta seleccionada. Hay timeout SQL de 15 segundos por tarjeta y memoización solo dentro de la ejecución, sin promesa de límite total de tiempo o memoria Ruby.

El XLSX conserva el contexto efectivo y los avisos de recorte; POST export acepta el cuerpo estructurado y GET sigue disponible. La descarga de detalles exige además permiso de datos de clientes. Los límites de detalle/pivote siguen vigentes y se declara si totales y categorías son completos, omitidos o desconocidos. Políticas OSS/Enterprise y selección de conversaciones autorizadas siguen aplicándose.

## Persistencia, conversión y rollback

Aplicar `20261211120000_version_saved_report_panels.rb` antes de servir el código. Añade versión (existentes 1), zona nullable, respaldo JSON y lock_version. No convierte registros ni cambia su JSON de lógica. `db/schema.rb` procede del volcado de PostgreSQL aislado, con solo esas columnas y su constraint.

Los v1 muestran Configuración anterior. Leer, renombrar y marcar favorito no convierte su lógica. La revisión de conversión compara resultados anteriores y propuestos por tarjeta. Traducir alcance antiguo solo cuando sea inequívoco; OR, condiciones repetidas, recursos eliminados y propios incompletos bloquean la conversión. Aceptar la propuesta aún no escribe: el usuario debe guardar explícitamente. Cancelar conserva v1. La conversión guarda la definición anterior exacta y preserva orden, tamaño, nombre y favorito. Actualizaciones v2 y conversiones exigen `expected_lock_version`; una edición desactualizada recibe 409.

El JSON v2 se guarda con envoltura `__panel_schema: 2`, que el lector nuevo desenvuelve y el runner antiguo rechaza en lugar de calcularlo ignorando semántica. No desplegar un binario anterior mientras existan v2. Para retirar la función, mantener el lector v2 y suspender creación/conversión; restaurar individualmente los convertidos con `panel.restore_legacy_definition!` tras revisar el respaldo y exportar cambios posteriores. Los v2 nuevos no tienen equivalente legado: conservar lector o respaldarlos y retirarlos explícitamente. La migración down se niega mientras exista cualquier v2. Nunca bajar la versión manualmente ni eliminar columnas perdiendo zona/fecha.

Se ensayó up/down/up en un schema aislado de `paneles_fase1_test`, comprobando JSON v1 idéntico y rechazo de down ante v2. Las pruebas de ciclo completo verifican restauración exacta de una conversión.

## Verificación

Fixtures P01–P17 en `spec/fixtures/reports/panels_phase1.json` registran antecedentes v1, no equivalencias prometidas. Las pruebas de Paneles cubren estructura, recursos, permisos, fechas, poblaciones, overrides, errores, límites, export y legado. Consultar el informe externo `PANELES-FASE1-D.md` para comandos, resultados finales, medición de doce alcances, URL y capturas reales. Los datos de preview son sintéticos; producción no se modifica. Sin push ni PR; aprobación visual del dueño pendiente antes de cualquier PR.
