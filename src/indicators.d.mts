export function canReadIndicators(role:unknown):boolean;
export type IndicatorKey="coverage_gap_posts"|"maintenance_open_count"|"patrol_completion_pct";
export type IndicatorDefinition={metric_key:IndicatorKey;definition_version:1;source_module:"monitoring"|"equipment";unit:"count"|"percent";temporal_kind:"snapshot"|"period";source_enabled:boolean};
export const INDICATOR_DEFINITIONS:Readonly<Record<IndicatorKey,Readonly<{source_module:IndicatorDefinition["source_module"];unit:IndicatorDefinition["unit"];temporal_kind:IndicatorDefinition["temporal_kind"];label:string;definition:string}>>>;
export function validIndicatorCatalog(x:unknown):x is IndicatorDefinition[];

export type IndicatorValue=IndicatorDefinition&{status:"ok"|"no_data"|"source_disabled";value:number|null;numerator:number|null;denominator:number|null};
export type IndicatorSnapshot={as_of:string;from_day:string;to_day:string;days:7|30;rows:IndicatorValue[]};
export function indicatorDays(x:unknown):7|30;
export function validIndicatorSnapshot(x:unknown):x is IndicatorSnapshot;

export type IndicatorDaily={day:string;numerator:number;denominator:number;status:"ok"|"no_data";value:number|null};
export type IndicatorDashboard={snapshot:IndicatorSnapshot;patrol_daily:IndicatorDaily[]};
export function validIndicatorDashboard(x:unknown):x is IndicatorDashboard;

export type IndicatorReportRow=Omit<IndicatorValue,"status">&{status:IndicatorValue["status"]|"suppressed"};
export type IndicatorReport={format:"vorantheus-indicator-report-v1";privacy_threshold:5;organization_id:string;site_id:string;as_of:string;from_day:string;to_day:string;days:7|30;rows:IndicatorReportRow[]};
export const INDICATOR_PRIVACY_THRESHOLD:5;
export function validIndicatorReportDays(x:unknown):x is "7"|"30";
export function validIndicatorReport(x:unknown,org:string,site:string,days:number):x is IndicatorReport;
