# F11.03 — Validación de llegada y vínculo transaccional

La consulta de QR no autoriza por sí misma el ingreso. El operador autenticado confirma presencialmente identidad y autorización conforme al procedimiento del puesto; el servidor revalida empresa, módulo, turno, puesto, referencia, revocación, cancelación y ventana [inicio, fin).

La migración 044 crea un vínculo inmutable entre visita, prerregistro e invitación, con FK compuesta y restricción de unicidad por prerregistro. El mismo actor/turno/referencia/solicitud recupera el mismo recibo; otra solicitud no duplica la visita. La fila del prerregistro se bloquea y actualiza en la misma transacción que la visita y la auditoría. Una llegada no se cancela, revoca o reemite; la salida se registra en Visitantes como antes. Los accesos manuales permanecen independientes. Los datos de nombre y motivo provienen del prerregistro, no del cliente.

La vista de invitaciones excluye consumidas y el panel administrativo distingue Llegada registrada. No se almacena la referencia original en la base ni en URL. El flujo requiere conexión y no verifica documentos digitales ni sustituye el procedimiento humano; no activa atención automática o control físico.

Pruebas: SQL de llegada, idempotencia, aislamiento, cancelación, vigencia, confirmación, salida, vínculo y auditoría. CI y validación presencial de cámara/Auth real son gates distintos. F11.04 ampliará seguimiento y reportes.
