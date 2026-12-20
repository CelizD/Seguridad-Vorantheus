import { MyShifts } from "./my-shifts";
export const dynamic="force-dynamic";
export default function Page({searchParams}:{searchParams:Promise<{from?:string;to?:string}>}){return <MyShifts searchParams={searchParams}/>;}
