export const DRILL_STATUSES: Readonly<Record<string,string>>;
export const DRILL_OUTCOMES: Readonly<Record<string,string>>;
export function canHandlePanicDrill(role:unknown):boolean;
export function validDrillStatus(value:unknown):boolean;
export function validDrillTransition(expected:unknown,next:unknown,outcome:unknown):boolean;

export const DRILL_TARGETS: Readonly<Record<string,string>>;
export const DRILL_REASONS: Readonly<Record<string,string>>;
export const DRILL_REVIEWS: Readonly<Record<string,string>>;
export function validDrillFollowup(stage:unknown,target:unknown,detail:unknown):boolean;
