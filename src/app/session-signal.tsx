"use client";
import { useEffect } from "react";
export const GUARD_SIGNAL_KEY="sv-guard-local-context";
// Advisory cross-tab lock signal only. It is not an authentication credential.
export function publishGuardContext(scope:string|null){
  const value=scope??"locked";
  try{localStorage.setItem(GUARD_SIGNAL_KEY,value);}catch{}
  try{const channel=new BroadcastChannel(GUARD_SIGNAL_KEY);channel.postMessage(value);channel.close();}catch{}
}
export function SessionSignal({scope}:{scope:string|null}){
  useEffect(()=>{publishGuardContext(scope);},[scope]);
  return null;
}
