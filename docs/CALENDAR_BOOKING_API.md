# Motor de servicios y recursos de Citas

Aplicar las migraciones `20261228100000`, `20261228101000`, `20261228102000` y `20261228103000` antes de servir este código. Sustituyen las versiones inéditas de las entregas anteriores; separan columnas, índices concurrentes y validación de claves. No rellenan citas anteriores. Sin servicios en la petición se conserva el contrato de reservas existente y la configuración de Captain.

Índices y validación desactivan temporalmente el timeout general de consultas de 14 segundos para permitir escaneos grandes; mantienen `lock_timeout = 5s`. Ambos ajustes se restauran al salir.

El catálogo de recursos de un agente solo incluye recursos activos y los campos `id`, `name`, `kind`, `active`, `calendar_service_ids` (servicios activos). Teléfono, correo, contadores y recursos inactivos se reservan a administradores.

El catálogo de servicios del agente también oculta servicios y recursos inactivos, y no devuelve contadores administrativos.

Al mover una cita con servicio, clientes e IA respetan la antelación y el plazo actuales. El equipo puede sobrepasarlos para un movimiento futuro; la respuesta lo indica con `service_limits_overridden: true`. Ningún actor puede mover a una hora pasada.

Las reservas y movimientos que afectan recursos guardan una provisional antes de escribir en Google. Es interna, no es una cita y no dispara avisos, informes ni atributos. Ocupa persona y lugar aunque se pierda Redis. Un resultado incierto permanece ocupado y se reconcilia con un ID remoto preasignado, sin repetir el POST. A los cinco minutos queda pendiente de revisión automática por el trabajo existente de reconciliación; si Google no está disponible, se conserva la ocupación. Se libera ante rechazo definitivo o ausencia comprobada; al confirmar se convierte en cita normal. La llamada remota se hace fuera de la transacción de la provisional.

Todas las rutas siguientes comienzan con `/api/v1/accounts/:account_id/integrations`. Usan la autenticación y pertenencia a cuenta actuales. Los identificadores del cuerpo JSON son enteros positivos; los booleanos son `true` o `false`, sin conversiones desde texto.

| Ruta | Permiso | Función |
| --- | --- | --- |
| `GET /calendar_resources` | Miembro de la cuenta | Catálogo de personas y lugares |
| `POST /calendar_resources` | Administrador | Crear recurso |
| `PATCH /calendar_resources/:id` | Administrador | Editar recurso |
| `DELETE /calendar_resources/:id` | Administrador | Desactivar, sin borrar citas |
| `GET /calendar_services` | Miembro de la cuenta | Catálogo de servicios y asociaciones |
| `POST /calendar_services` | Administrador | Crear servicio |
| `PATCH /calendar_services/:id` | Administrador | Editar servicio y asociaciones |
| `DELETE /calendar_services/:id` | Administrador | Desactivar servicio |
| `GET /calendar_schedules` | Administrador | Agendas de conexiones activas; proporciona sus identificadores internos |
| `GET /calendar_schedules/:id` | Administrador | Leer horario |
| `PATCH /calendar_schedules/:id` | Administrador | Guardar tramos y fechas cerradas |
| `GET /calendar_availability` | Miembro de la cuenta | Consultar horas libres |
| `POST /calendar_connections/events` | Permisos actuales de Calendario y conversación | Reservar |

## Recursos

Obtener primero `id` de la agenda mediante `GET /calendar_schedules`. Es distinto de `external_id`, el identificador de Google.

```json
{
  "name": "Dr. León",
  "kind": "external",
  "calendar_connection_calendar_id": 12,
  "active": true
}
```

`kind`: `team`, `external` o `place`. `user_id` es opcional y solo corresponde a `team`, con un usuario de la misma cuenta. Para retirarlo se envía `null`. `phone_number` (E.164) y `email` son opcionales; se pueden vaciar con `""`. No se envían avisos a externos.

La agenda debe estar habilitada y su conexión activa al crear o reactivar el recurso. Después de usarlo en una cita, su agenda y su categoría persona/lugar quedan fijas para conservar el historial y las reprogramaciones. Se puede cambiar entre `team` y `external`, ajustar los datos y desactivar. Para otra agenda se crea otro recurso.

## Servicios

```json
{
  "name": "Consulta",
  "duration_minutes": 30,
  "buffer_minutes": 10,
  "selection_mode": "first_available",
  "min_notice_minutes": 60,
  "booking_window_days": 60,
  "calendar_resource_ids": [21, 22, 30],
  "active": true
}
```

Duración: 5–240 minutos. Pausa posterior: 0–240. Antelación mínima: entero no negativo. Plazo: 1–365 días. Valores por defecto: pausa y antelación 0, plazo 60, `customer_choice`, activo.

`calendar_resource_ids` sustituye las asociaciones en una transacción; admite `[]` para quitarlas. Una persona o lugar de otra cuenta se rechaza. Si hay un único lugar asociado se elige automáticamente; si hay varios se exige `calendar_place_id`. Un servicio con personas desactivadas no se convierte en alquiler del lugar. Un servicio deliberadamente asociado solo a un lugar sí puede reservarlo.

En `customer_choice`, varias personas requieren una selección. Con una sola se deduce. En `first_available`, se ordenan las personas por cantidad de citas futuras vigentes de todos sus servicios y luego por identificador. Se prueba en ese orden bajo exclusión. Una selección explícita se respeta.

Las respuestas de recursos y servicios incluyen `future_appointments_count`. Desactivar o retirar asociaciones conserva las citas; moverlas y cancelarlas conserva servicio, persona, lugar, duración y pausa originales.

## Horario

```json
{
  "weekly_intervals": {
    "1": [[480, 720], [780, 1080]],
    "2": [[480, 720], [780, 1080]],
    "6": [[540, 780]]
  },
  "closed_dates": ["2030-01-01"]
}
```

Días: `0` domingo a `6` sábado. Cada par contiene minutos desde medianoche; debe estar ordenado, sin cruces, entre 0 y 1440. Con tramos configurados, un día ausente está cerrado. `{}` restaura `hour_start`, `hour_end` y `working_days`; `[]` elimina las fechas cerradas. Una fecha cerrada prevalece sobre el horario semanal. Todo se interpreta en la zona horaria de la cuenta, sin copiarla al recurso.

## Disponibilidad y reserva

`GET /calendar_availability?calendar_service_id=7&from=2030-01-15T09:00:00-05:00&to=2030-01-16T00:00:00-05:00`

Filtros opcionales: `calendar_resource_id`, `calendar_place_id`. Máximo 31 días por consulta, sin limitar la cantidad de personas del negocio. Ofrece inicios cada cinco minutos dentro de los tramos. La pausa posterior ocupa agenda y debe caber antes del cierre o descanso. La respuesta contiene `payload` (inicio, fin, persona y lugar) y `unavailable_calendar_ids` para agendas que no pudieron comprobarse.

La lectura agrupa por conexión activa y envía hasta 50 agendas por llamada Google `freeBusy`, con hasta cuatro lotes en paralelo. Para una conexión con 51 agendas son dos llamadas. No hay una llamada por hora ofrecida. Un error individual de agenda no habilita horas sin verificar. La renovación de credenciales, si hace falta, añade una llamada OAuth por lote que necesite renovar.

```json
{
  "calendar_service_id": 7,
  "calendar_resource_id": 21,
  "calendar_place_id": 30,
  "start": "2030-01-15T09:00:00-05:00",
  "idempotency_key": "reservation-unique-key"
}
```

Enviar al endpoint existente `POST /calendar_connections/events`. Con servicio, conexión, agenda, resumen y fin se derivan en el servidor; un `end` suministrado no cambia la duración. Los campos actuales de contacto, conversación, invitación y avisos siguen disponibles y sujetos a sus permisos.

El motor vuelve a comprobar horarios, límites, actividad, asociaciones y ocupación con los candados de persona y lugar adquiridos por identificador de agenda ordenado. Cada intento consulta Google para sus agendas distintas y realiza una creación si están libres; las lecturas de eventos conservan su paginación actual. Un resultado de escritura incierto no provoca un segundo intento con otra persona en la misma petición.

Las modificaciones y cancelaciones siguen usando los endpoints existentes de eventos, con su conexión y agenda originales. No se reasignan sus referencias. Los errores de choque de recursos no incluyen títulos, contactos ni personas de otras citas. Una selección o agenda ocupada por otro proceso puede responder `slot_busy` para que el cliente vuelva a consultar.

## Aviso de cambio

`cita_cambio` agrega la función `reschedule` al catálogo existente (es/en, utilidad, cuatro valores, Confirmar/Reagendar/Cancelar). Las tres plantillas originales no se modifican. La función nueva requiere plantilla aprobada **y vinculada** por el flujo actual de recursos/plantillas; no se adopta automáticamente solo por nombre. Las tres funciones anteriores conservan su compatibilidad histórica.

Sin ese vínculo, los mensajes normales y el bloqueo `reschedule_window_closed` siguen como antes. Con vínculo aprobado, puede avisarse fuera de las 24 horas. Dentro de la ventana se conserva el mensaje normal. `NoticeOccurrence` invalida los botones de avisos previos, incluso al mover A→B→A. El resumen guardado de un servicio con persona alimenta `{{cita}}`, por ejemplo «Consulta con Dr. León».
