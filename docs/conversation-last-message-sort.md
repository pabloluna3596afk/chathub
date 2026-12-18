# Orden por último mensaje público

El timestamp y sus índices ya existen. Las cuentas nuevas nacen listas para este orden; las anteriores requieren reconciliar su historia. No es un derecho de plan. La API y el menú solo lo ofrecen después de completar el relleno de la cuenta. El orden por remitente (`last_message_from`) sigue siendo independiente.

Antes de desplegar, comprueba en staging que los índices `index_conversations_on_account_newest_message` y `index_conversations_on_account_oldest_message` son válidos y que todos los procesos web y workers mantienen `last_message_at`. Haz backup y mide latencia/carga de PostgreSQL.

Desde un runner Rails del entorno que corresponda, con el código nuevo y un worker que consuma `async_database_migration`:

```ruby
account = Account.find(account_id)
Migration::BackfillConversationLastMessageAtJob.perform_later(account)
```

El job captura el límite superior y procesa lotes de 100 conversaciones. Cada continuación transporta ese límite y la intención de habilitar el orden. Solo al terminar la ejecución completa marca `internal_attributes['last_message_sort_ready'] = true`, conservando las otras claves. Un fallo deja la cuenta sin habilitar; reintentar el recorrido completo es idempotente y no retrocede timestamps de mensajes nuevos.

Los rangos manuales `perform_later(account, after_id, through_id)` sirven para medir o preparar una parte y **no habilitan** la cuenta. Después ejecuta el recorrido completo. No establezcas el marcador a mano ni pases `enable_sort: true` a un rango parcial. No hay que sincronizar planes ni tocar bits de funciones.

Contrasta muestras con mensajes públicos, notas privadas, actividad, importaciones y conversaciones vacías. El timestamp debe corresponder al máximo de mensajes públicos; los vacíos quedan al final en ambos sentidos y los empates se resuelven por display_id. Verifica paginación y mensajes que llegan durante el relleno. El job no modifica `updated_at` ni `last_activity_at` de las conversaciones.

Tras el log de finalización, recarga el dashboard para obtener `last_message_sort_ready` de la cuenta. Las preferencias existentes de estado/orden y los órdenes propios se conservan. Hasta entonces una petición explícita de orden por último mensaje público usa último movimiento descendente.

No ejecutes `db:test:prepare` sobre una base existente. Para pruebas, sigue `docs/TESTING.md` y usa PostgreSQL y Redis aislados. Si se revierte a código sin escritores de `last_message_at`, retira el marcador de disponibilidad de las cuentas afectadas bajo bloqueo y repite el relleno completo después de restaurar escritores, antes de ofrecer de nuevo ese orden.
