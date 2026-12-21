export const roleLabels: Record<string, string> = {
  owner: "Propietario", admin: "Administrador", operations: "Gerente de operaciones",
  auditor: "Auditor", supervisor: "Supervisor", monitor: "Monitorista", guard: "Operador / guardia", hr: "Recursos Humanos",
};
export const inviteLabels: Record<string,string> = { pending:"Pendiente", accepted:"Aceptada", revoked:"Revocada", expired:"Vencida" };
export const staffLabels: Record<string,string> = { superadmin:"Superadministrador",platform_admin:"Administrador de plataforma",support:"Soporte" };
export const statusLabels: Record<string,string> = { active:"Activo",suspended:"Suspendido" };
export const planLabels: Record<string,string> = { pilot:"Piloto",standard:"Estándar" };
export const moduleLabels: Record<string,string> = { visitors:"Control de visitantes",monitoring:"Centro de monitoreo",client_portal:"Portal del cliente",equipment:"Equipo y activos",supervision:"Supervisiones",forms:"Formularios configurables",preregistration:"Prerregistro de visitantes",vehicles:"Control de vehículos",panic_drills:"Simulacros de pánico (sin alertas reales)",communication:"Comunicación",automation:"Automatización (sólo simulación)",integrations:"Integraciones (borradores sin conexión)",indicators:"Indicadores",asset_goods:"Activos y mercancías",parcels:"Paquetería",emergencies:"Emergencias (sandbox)",prepayroll:"Prenómina (sandbox)",commercial:"Administración comercial (sandbox)" };
