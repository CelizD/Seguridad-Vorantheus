import type { Metadata } from "next";
import { MyShifts } from "../../account/shifts/mine/my-shifts";
export const dynamic="force-dynamic";
export const metadata:Metadata={title:"Mis turnos | Seguridad Vorantheus",manifest:"/guard-assets/manifest.webmanifest"};
export default function Page({searchParams}:{searchParams:Promise<{from?:string;to?:string}>}){return <MyShifts searchParams={searchParams} inGuard/>;}
