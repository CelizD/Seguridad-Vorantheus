export const SAMPLE_LABELS:Readonly<Record<string,string>>;
export type PlotInput={sample_state:string;latitude:number|null;longitude:number|null};
export type PlotPoint={lat:number;lon:number;indices:number[];x:number;y:number};
export function plotSamples(rows:PlotInput[]):{points:PlotPoint[];minLat:number;maxLat:number;minLon:number;maxLon:number}|null;
