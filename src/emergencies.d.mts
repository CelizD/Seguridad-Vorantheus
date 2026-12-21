export type EmergencyPoint={point_id:string;post_id:string;post_name:string;created_at:string;retired_at:string|null};
export const emergencyPointStates:readonly ("all"|"active"|"retired")[];
export function canReadEmergencyPoints(role:unknown):boolean;
export function canManageEmergencyPoints(role:unknown):boolean;
export function validEmergencyPoint(x:unknown):x is EmergencyPoint;


export type EmergencyScenarioKind="fire"|"medical"|"evacuation"|"service_disruption"|"other";
export type EmergencyExerciseMode="tabletop"|"synthetic";
export type EmergencyDocumentationKind="none"|"checklist_declared";
export type EmergencySimulation={event_id:string;scenario_kind:EmergencyScenarioKind;exercise_mode:EmergencyExerciseMode;documentation_kind:EmergencyDocumentationKind;simulation_only:true;recorded_at:string};
export const emergencyScenarioKinds:readonly EmergencyScenarioKind[];
export const emergencyExerciseModes:readonly EmergencyExerciseMode[];
export const emergencyDocumentationKinds:readonly EmergencyDocumentationKind[];
export const emergencyScenarioLabels:Readonly<Record<EmergencyScenarioKind,string>>;
export const emergencyModeLabels:Readonly<Record<EmergencyExerciseMode,string>>;
export const emergencyDocumentationLabels:Readonly<Record<EmergencyDocumentationKind,string>>;
export function validEmergencySimulationInput(scenario:unknown,mode:unknown,documentation:unknown):boolean;
export function validEmergencySimulation(x:unknown):x is EmergencySimulation;

export type EmergencyCoordinationState="registered"|"reviewed"|"closed";
export type EmergencyCoordination=EmergencySimulation&{state:EmergencyCoordinationState;version:0|1|2;state_at:string};
export const emergencyCoordinationStates:readonly EmergencyCoordinationState[];
export const emergencyCoordinationLabels:Readonly<Record<EmergencyCoordinationState,string>>;
export function emergencyNextState(version:unknown):"reviewed"|"closed"|null;
export function validEmergencyCoordination(x:unknown):x is EmergencyCoordination;

export type EmergencyHistory={event_id:string;event_kind:EmergencyCoordinationState;event_at:string;scenario_kind:EmergencyScenarioKind;simulation_only:true};
export function validEmergencyHistory(x:unknown):x is EmergencyHistory;
export type EmergencyReportKey=EmergencyCoordinationState;
export type EmergencyReport={format:"vorantheus-emergency-simulation-report-v1";simulation_only:true;privacy_threshold:5;organization_id:string;site_id:string;days:7|30;from_day:string;to_day:string;as_of:string;rows:{key:EmergencyReportKey;status:"ok"|"suppressed";count:number|null}[]};
export const emergencyReportKeys:readonly EmergencyReportKey[];
export function validEmergencyReportDays(x:unknown):x is "7"|"30";
export function validEmergencyReport(x:unknown,org:string,site:string,days:number):x is EmergencyReport;
