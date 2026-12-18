# Integración upstream 4.21: segunda ronda

Esta entrega integra los ocho bloques aplicables pendientes de la segunda ronda sobre `develop`, después del PR #35. Conserva los planes SaaS, permisos, privacidad, las tres bolsas de IA, una reserva por ejecución y el compositor propio.

## Alcance

| Área | Cambio |
|---|---|
| OAuth y Slack | Inicio Google por POST con CSRF, estado de navegador de un uso, callbacks vinculados y verificación de firma Slack. |
| Seguridad y conversaciones | Identidad de contactos, MFA, agentes compartidos, precarga, participantes, navegación y sonido opt-in. HMAC sigue predeterminado. |
| Centro de Ayuda y contactos | Versiones, diferencias y restauración de artículos, portales protegidos por contraseña, aislamiento de relaciones, pie del portal y notas paginadas. |
| Imágenes | libvips 8.18.7 compilado con checksum; TIFF bloqueado en variantes y cargadores. Se conservan originales y audio. |
| Runtime | Actualizaciones de Ruby, Rails, Node y dependencias frontend; Showcase; CSS separado para widget y encuestas; retirada de Ninja Keys sin usos. |
| Correo | Persistencia individual antes de descargar el siguiente mensaje IMAP, conservando encabezados, sanitización y adjuntos. |
| Informes y exportaciones | Detalle de heatmaps, exportaciones privadas de contactos y conversaciones, columnas y filtros, muestra previa, historial, retención, concurrencia y recuperación. |
| Captain y resumen anual | Traducción literal, handoffs, telemetría, sincronización documental por asistente, formato por canal, ayuda de métricas y borradores asíncronos autorizados. Resumen anual precalculado con descarga PNG. |

Las variables conservan su catálogo autorizado y las etiquetas en español. Tanto el menú del botón «Añadir variable» como el del cursor ajustan su ancho al contenido sin imponer un mínimo. Los otros selectores conservan sus valores predeterminados.

## Revisión de producto

El dueño aprobó las pantallas de la preview y, después, el ajuste final de ambos menús de variables el 18 de diciembre de 2026. Las imágenes siguientes pertenecen a la aplicación real con datos locales DEMO.

| Vista | Captura |
|---|---|
| Borrador de Captain en móvil | [Abrir](images/up421-ronda2/captain-mobile.png) |
| Vista previa de exportación | [Abrir](images/up421-ronda2/exportacion-preview.png) |
| Resumen anual | [Abrir](images/up421-ronda2/resumen-anual.png) |
| Selector del botón, lista completa | [Abrir](images/up421-ronda2/variables-boton.png) |
| Selector del botón, filtrado | [Abrir](images/up421-ronda2/variables-boton-filtrado.png) |
| Selector del cursor | [Abrir](images/up421-ronda2/variables-cursor.png) |

Las tres primeras capturas proceden de `b129e5fcc`; las tres de variables, de `d3a871f96`. Las capturas no acreditan envíos ni integraciones con proveedores reales. La generación de borradores utilizó un proveedor HTTP simulado dentro de la red Docker local.

Para la revisión manual: abrir las ayudas de métricas; generar y aceptar un borrador comprobando que no se envía ni incluye la nota interna; mostrar una muestra de exportación sin crearla; descargar una exportación autorizada; revisar versiones y acceso al portal; abrir el resumen anual y descargar su PNG. En respuestas predefinidas, probar las dos aperturas del selector, buscar una variable y cerrar con Escape conservando el formulario. Repetir los controles principales en móvil.

## Procedencia de la validación local

- Los 16 recorridos finales de integración en `b129e5fcc` no registraron excepciones JavaScript ni desbordamiento horizontal del documento.
- La compilación y preview de `d3a871f96` pasaron, con 584 archivos de fuente auditados sin diferencias. Ambos selectores se comprobaron en escritorio y móvil, con y sin filtro, y Escape conserva el borrador. Pasaron 40 pruebas existentes de los cuatro componentes afectados y sus consumidores.
- La tanda focal de integración frontend de G aprobó 1101 pruebas en 52 archivos antes de los ajustes finales. Las tandas posteriores de exportaciones, métricas, compositor y variables se verificaron por separado; los recuentos se solapan.
- Las tandas backend cubrieron OAuth, identidad, portales, exportaciones, IMAP, versiones, traducción, reservas y borradores. RuboCop no encontró ofensas en líneas modificadas sobre los 319 archivos Ruby afectados; la deuda heredada fuera del diff no se presenta como corregida.
- El árbol Ruby permanece idéntico al control de `ae0ae18e9`. El esquema se volcó desde una base aislada y se cargó en otra base vacía exclusiva, sin desactivar protecciones.
- La imagen Alpine amd64 de `b129e5fcc` compiló y pasó el smoke: Ruby 3.4.13, Rails 8.0.5.2, gRPC 1.86.0, Node 24.22.1 y libvips 8.18.7. PNG/JPEG/WebP decodifican; TIFF automático y explícito se rechazan. Los cambios posteriores a ese commit son de interfaz y documentación.
- La suite completa y el build nativo arm64 se comprobarán en los resultados de Actions de este PR. Ningún resultado histórico se presenta como una ejecución completa del HEAD del PR.

## Despliegue después del merge

El despliegue productivo usa arm64. Verificar su build antes de fusionar; crear el PR no publica la imagen ni despliega esta rama.

Aplicar estas seis migraciones aditivas antes de servir el código nuevo:

1. `20261123141421_create_contact_identity_signing_keys.rb`
2. `20261123141424_add_verified_attributes_to_contacts.rb`
3. `20261202172411_add_active_account_index_to_data_exports.rb`
4. `20261202172547_create_data_export_batches.rb`
5. `20261208064609_create_article_versions.rb`
6. `20261214130124_add_password_digest_to_portals.rb`

En el contenedor del entorno que se va a desplegar, ejecutar `bundle exec rails db:migrate` mediante el procedimiento habitual. Mantener el backup y el orden de despliegue del entorno; no usar `db:test:prepare`. Las seis migraciones ya están aplicadas en la preview aislada, no en producción.

Configurar `SLACK_SIGNING_SECRET` para las instalaciones que usan Slack y verificar sus firmas y las URLs de callback con los proveedores reales. Los callbacks inválidos o los webhooks sin firma válida se rechazan.

El resumen anual requiere preparación manual, por ejemplo `bundle exec rake 'year_in_review:build[2026,ID_DE_CUENTA]'` sustituyendo la cuenta. No se consulta todo el año dentro de una petición web ni se ejecuta este cálculo automáticamente al desplegar.

Verificar tras el despliegue: acceso de agentes, OAuth, cola de borradores, reservas y consumo, exportaciones privadas y su caducidad, acceso a portales protegidos e IMAP. SMTP, Slack y OAuth reales requieren comprobación con la configuración del entorno; los dobles locales no los acreditan.

## Diferencias que permanecen con upstream

Esta entrega no declara paridad total con Chatwoot 4.21.

- #17067 requiere ConversationMonitors, que no existe en este fork. No se reduce el registro de CopilotScreening con un muestreo sin consumidor.
- #17064 requiere el flujo completo de reenvío saliente #15871 y ForwardEmailPanel. Ese flujo no se incluye.
- #16952, tarjeta configurable de ayuda de facturación, queda pendiente.
- El trial Stripe Cloud sin tarjeta se excluye expresamente para conservar las reglas SaaS. Los cambios de permisos del instalador nativo no corresponden al despliegue Docker.
- Se conservan las piezas internas de identidad JWT con HMAC predeterminado; no se activa JWT globalmente.
- Fuera del diferencial de esta ronda permanecen las llamadas de WhatsApp (salud, horarios y perdidas) y Shopify App Embed.
- Se incorporan las claves nuevas de producto en inglés y español neutro; no se importan a ciegas los lotes completos de Crowdin.
