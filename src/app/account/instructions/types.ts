export type InstructionSummary={instruction_id:string;site_id:string;post_id:string|null;post_name:string|null;revision_id:string;version:number;title:string;priority:"normal"|"urgent";published_at:string;active:boolean;current_expected:number;current_read:number;total_read:number};
export type InstructionDetail=InstructionSummary&{site_name:string;current_revision_id:string;archived_at:string|null;body:string;published_by:string};
export type InstructionVersion={revision_id:string;version:number;title:string;priority:"normal"|"urgent";published_at:string;is_current:boolean};
export type InstructionReader={user_id:string;display_name:string;employee_number:string;current_recipient:boolean;acknowledged_at:string|null};
export type OwnInstruction={instruction_id:string;site_name:string;post_name:string|null;revision_id:string;version:number;title:string;body:string;priority:"normal"|"urgent";published_at:string;acknowledged_at:string|null};
