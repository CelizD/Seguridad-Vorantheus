export function canReadIndicators(role:unknown):boolean;
export type IndicatorKey="coverage_gap_posts"|"maintenance_open_count"|"patrol_completion_pct";
export type IndicatorDefinition={metric_key:IndicatorKey;definition_version:1;source_module:"monitoring"|"equipment";unit:"count"|"percent";temporal_kind:"snapshot"|"period";source_enabled:boolean};
export const INDICATOR_DEFINITIONS:Readonly<Record<IndicatorKey,Readonly<{source_module:IndicatorDefinition["source_module"];unit:IndicatorDefinition["unit"];temporal_kind:IndicatorDefinition["temporal_kind"];label:string;definition:string}>>>;
export function validIndicatorCatalog(x:unknown):x is IndicatorDefinition[];
