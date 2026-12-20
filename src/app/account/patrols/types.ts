export type Point={point_id:string;site_id:string;site_name:string;point_code:string;name:string;instructions:string;active:boolean;revision:number;has_location:boolean;latitude:number|null;longitude:number|null;radius_m:number|null;used_by_active_route:boolean};
export type PatrolRoute={route_id:string;site_id:string;site_name:string;post_id:string;post_name:string;revision_id:string;version:number;name:string;interval_minutes:number;enabled:boolean;point_ids:string[];point_labels:string[]};
export type Site={id:string;name:string};
export type Post={id:string;name:string;site_id:string};
