"use client";
import {useCallback,useEffect,useMemo,useRef,useState} from "react";
import {createGuardQueue,makeScope,syncGuardQueue,MAX_PENDING,type GuardQueue,type SyncResult} from "../../guard-queue.mjs";
import {GUARD_SIGNAL_KEY,publishGuardContext} from "../session-signal";

type InstallEvent=Event&{prompt():Promise<void>;userChoice:Promise<{outcome:string}>};
const errors:Record<string,string>={
  session:"La sesión debe verificarse nuevamente. Tus registros siguen guardados en este dispositivo.",
  scope:"La empresa o los permisos cambiaron. Verifica tu sesión antes de continuar.",
  conflict:"El servidor rechazó un identificador o fecha. El registro sigue pendiente; revisa el reloj y contacta a soporte.",
  receipt:"La respuesta del servidor no coincide con el registro. No se eliminó de la cola.",
  unavailable:"El servidor no está disponible. Se conservarán los pendientes.",
  network:"No se pudo conectar al servidor. Se conservarán los pendientes.",
  origin:"La solicitud no pudo verificarse. Vuelve a entrar a la aplicación.",
  invalid:"El registro requiere revisión. Se mantuvo en la cola.",
  locked:"Interfaz local bloqueada. Vuelve a verificar tu sesión.",
};
export function GuardWorkspace({userId,organizationId,organizationName,roleLabel,formsEnabled,vehiclesEnabled,panicDrillsEnabled,goodsEnabled,parcelsEnabled,emergenciesEnabled}:{
  userId:string;organizationId:string;organizationName:string;roleLabel:string;formsEnabled:boolean;vehiclesEnabled:boolean;panicDrillsEnabled:boolean;goodsEnabled:boolean;parcelsEnabled:boolean;emergenciesEnabled:boolean;
}){
  const scope=useMemo(()=>makeScope(userId,organizationId),[userId,organizationId]);
  const queueRef=useRef<GuardQueue|null>(null),busyRef=useRef(false),lockedRef=useRef(false);
  const [ready,setReady]=useState(false),[locked,setLocked]=useState(false),[online,setOnline]=useState(true);
  const [pending,setPending]=useState(0),[confirmed,setConfirmed]=useState(0),[busy,setBusy]=useState(false);
  const [message,setMessage]=useState(""),[offlineReady,setOfflineReady]=useState(false);
  const [installEvent,setInstallEvent]=useState<InstallEvent|null>(null),[installed,setInstalled]=useState(false);
  const lock=useCallback(()=>{lockedRef.current=true;setLocked(true);setMessage(errors.locked);},[]);
  const refresh=useCallback(async()=>{if(queueRef.current&&!lockedRef.current)setPending((await queueRef.current.list(scope)).length);},[scope]);
  const sync=useCallback(async()=>{
    const queue=queueRef.current;
    if(!queue||busyRef.current||lockedRef.current||!navigator.onLine)return;
    busyRef.current=true;setBusy(true);setMessage("");
    try{
      const result=await syncGuardQueue(queue,scope,async payload=>{
        const response=await fetch("/api/guard/sync",{method:"POST",credentials:"same-origin",cache:"no-store",
          headers:{"Content-Type":"application/json"},body:JSON.stringify(payload),signal:AbortSignal.timeout(12000)});
        let body:SyncResult;
        try{body=await response.json();}catch{return {ok:false,reason:"receipt"};}
        if(!response.ok)return {ok:false,reason:body.ok?"receipt":body.reason};
        return body;
      },()=>!lockedRef.current);
      if(!lockedRef.current){
        setConfirmed(value=>value+result.confirmed);
        if(result.reason){
          if(["session","scope","origin"].includes(result.reason))lock();
          setMessage(errors[result.reason]??"No se confirmó el registro. Sigue pendiente.");
        }else if(result.confirmed)setMessage("Comprobaciones confirmadas por el servidor.");
      }
      await refresh();
    }catch{if(!lockedRef.current)setMessage("No se pudo consultar la cola local. No se confirmó ni descartó ningún pendiente.");}
    finally{busyRef.current=false;setBusy(false);}
  },[scope,refresh,lock]);
  useEffect(()=>{
    let active=true;
    const onNetwork=()=>{setOnline(navigator.onLine);if(navigator.onLine)void sync();};
    const onStorage=(event:StorageEvent)=>{if(event.key===GUARD_SIGNAL_KEY&&event.newValue!==scope.key)lock();};
    let channel:BroadcastChannel|undefined;
    try{channel=new BroadcastChannel(GUARD_SIGNAL_KEY);channel.onmessage=event=>{if(event.data!==scope.key)lock();};}catch{}
    window.addEventListener("storage",onStorage);window.addEventListener("online",onNetwork);window.addEventListener("offline",onNetwork);
    publishGuardContext(scope.key);setOnline(navigator.onLine);
    try{
      const queue=createGuardQueue(window.indexedDB);queueRef.current=queue;
      queue.list(scope).then(rows=>{if(active&&!lockedRef.current){setPending(rows.length);setReady(true);if(navigator.onLine&&rows.length)void sync();}})
        .catch(()=>{if(active)setMessage("El navegador no permite conservar registros locales.");});
    }catch{setMessage("El almacenamiento local no está disponible.");}
    return ()=>{active=false;channel?.close();window.removeEventListener("storage",onStorage);window.removeEventListener("online",onNetwork);window.removeEventListener("offline",onNetwork);};
  },[scope,lock,sync]);
  useEffect(()=>{
    let active=true;
    if(window.matchMedia("(display-mode: standalone)").matches)setInstalled(true);
    const capture=(event:Event)=>{event.preventDefault();setInstallEvent(event as InstallEvent);};
    const onInstalled=()=>{setInstalled(true);setInstallEvent(null);};
    window.addEventListener("beforeinstallprompt",capture);window.addEventListener("appinstalled",onInstalled);
    if("serviceWorker" in navigator&&window.isSecureContext){
      navigator.serviceWorker.register("/guard-sw.js",{scope:"/guard"})
        .then(()=>navigator.serviceWorker.ready).then(()=>{if(active)setOfflineReady(true);})
        .catch(()=>{if(active)setOfflineReady(false);});
    }
    return()=>{active=false;window.removeEventListener("beforeinstallprompt",capture);window.removeEventListener("appinstalled",onInstalled);};
  },[]);
  async function addCheck(){
    const queue=queueRef.current;
    if(!queue||lockedRef.current||busyRef.current)return;
    busyRef.current=true;setBusy(true);setMessage("");
    let saved=false;
    try{await queue.enqueue(scope);saved=true;await refresh();if(!lockedRef.current)setMessage("Comprobación guardada localmente. Pendiente de confirmar.");}
    catch{if(!lockedRef.current)setMessage(saved?"Registro guardado; no se pudo actualizar el conteo.":"No se pudo guardar. Revisa el espacio disponible o la cantidad de pendientes.");}
    finally{busyRef.current=false;setBusy(false);}
    if(saved&&navigator.onLine&&!lockedRef.current)void sync();
  }
  async function install(){
    if(!installEvent)return;
    try{await installEvent.prompt();await installEvent.userChoice;}
    finally{setInstallEvent(null);}
  }
  if(locked)return <main className="guard-shell"><header className="guard-header"><span className="brand-mark">V</span><strong>Seguridad Vorantheus</strong></header><section className="guard-main"><div className="card"><h1>Interfaz bloqueada</h1><p className="muted">Los pendientes no se eliminaron. Vuelve a conectar e ingresa a tu empresa para recuperarlos.</p><a className="guard-primary" href="/guard">Verificar sesión</a></div></section></main>;
  return <main className="guard-shell">
    <header className="guard-header"><div className="brand"><span className="brand-mark">V</span><span>Seguridad Vorantheus</span></div><div><a className="guard-link" href="/account/personnel/card">Credencial</a> · <a className="guard-link" href="/account">Cuenta</a></div></header>
    <section className="guard-main">
      <div className="guard-heading"><div><p className="eyebrow">OPERACIÓN</p><h1>{organizationName}</h1><p className="muted">{roleLabel}</p></div><span className={"state-pill "+(online?"positive":"neutral")}>{online?"Red disponible":"Sin conexión"}</span></div>
      <section className="card"><h2>Turnos y asistencia</h2><p className="muted">Abre Mis turnos con conexión. Si pierdes internet, mantén abierta la pantalla de turnos para capturar marcas pendientes.</p><a className="guard-primary" href="/guard/shifts">Mis turnos</a></section>
      <section className="card"><h2>Rondines digitales</h2><p className="muted">Escanea las etiquetas QR en el orden del recorrido asignado a tu puesto.</p><a className="guard-primary" href="/guard/patrols">Mis rondines</a></section>
      {formsEnabled&&<section className="card"><h2>Formularios asignados</h2><p className="muted">Consulta y responde los formularios asignados a tu cuenta.</p><a className="guard-primary" href="/guard/forms">Mis formularios</a></section>}
      <section className="card"><h2>Consignas operativas</h2><p className="muted">Consulta las indicaciones vigentes para tu puesto y confirma cada versión.</p><a className="guard-primary" href="/guard/instructions">Mis consignas</a></section>
      <section className="card"><h2>Bitácora digital</h2><p className="muted">Registra observaciones durante tu turno activo.</p><a className="guard-primary" href="/guard/logbook">Mi bitácora</a></section>
      <section className="card"><h2>Visitantes</h2><p className="muted">Registra entradas y salidas del puesto durante tu turno activo.</p><a className="guard-primary" href="/guard/visitors">Control de visitantes</a></section>
      {panicDrillsEnabled&&<section className="card"><h2>Entrenamiento</h2><p className="muted">Simulacros de pánico; no envía alertas ni solicita ayuda.</p><a className="guard-link" href="/guard/panic-drills">Registrar simulacro</a></section>}
      {emergenciesEnabled&&<section className="card"><h2>Emergencias · Solo simulación</h2><p className="muted">Registro ficticio por turno autorizado. No solicita ayuda ni emite alertas.</p><a className="guard-link" href="/guard/emergencies">Registrar evento simulado</a></section>}
      {parcelsEnabled&&<section className="card"><h2>Paquetería</h2><p className="muted">Registra la recepción observada por turno y punto autorizado.</p><a className="guard-primary" href="/guard/parcels">Recepción de paquetes</a></section>}
      {goodsEnabled&&<section className="card"><h2>Activos y mercancías</h2><p className="muted">Registra movimientos observados de bienes durante el turno.</p><a className="guard-primary" href="/guard/goods">Movimientos de bienes</a></section>}
      {vehiclesEnabled&&<section className="card"><h2>Vehículos</h2><p className="muted">Registra entradas y salidas de vehículos del puesto.</p><a className="guard-primary" href="/guard/vehicles">Control de vehículos</a></section>}
      <section className="card"><h2>Incidentes</h2><p className="muted">Reporta novedades y consulta el estado de seguimiento.</p><a className="guard-primary" href="/guard/incidents">Mis incidentes</a></section>
      <section className="card"><h2>Entrega y recepción</h2><p className="muted">Prepara un relevo con el operador entrante.</p><a className="guard-primary" href="/guard/handovers">Mis relevos</a></section>
      <div className="guard-metrics"><div className="card"><span>Pendientes locales</span><strong>{ready?pending:"—"}</strong></div><div className="card"><span>Confirmadas en esta sesión</span><strong>{confirmed}</strong></div></div>
      <section className="card guard-actions"><h2>Comprobar sincronización</h2><p className="muted">Guarda una comprobación técnica sin fotos, GPS ni documentos. No cuenta como asistencia ni rondín.</p>
        <button disabled={!ready||busy||pending>=MAX_PENDING} onClick={()=>void addCheck()}>{busy?"Procesando…":"Guardar comprobación"}</button>
        <button className="secondary" disabled={!ready||!online||busy||pending===0} onClick={()=>void sync()}>Sincronizar pendientes</button>
        {message&&<p className="notice" role="status">{message}</p>}
      </section>
      <section className="card"><h2>Instalar aplicación</h2><p className="muted">{installed?"La aplicación está en modo instalado.":offlineReady?"Pantalla offline preparada. Puedes instalarla desde tu navegador.":"Preparando la pantalla offline. Se requiere una primera visita con conexión."}</p>
        {!installed&&(installEvent?<button className="guard-install" onClick={()=>void install()}>Instalar</button>:<p className="hint guard-hint">Android: menú del navegador → Instalar aplicación. iPhone: Compartir → Añadir a pantalla de inicio.</p>)}
      </section>
      <section className="card"><h2>Trabajo sin conexión</h2><p className="muted">Si se pierde la red, puedes registrar comprobaciones mientras esta pantalla siga abierta. Al reabrir sin red, verás una pantalla segura; reconecta para verificar sesión y recuperar pendientes.</p><button className="secondary guard-install" onClick={()=>{lock();publishGuardContext(null);}}>Bloquear interfaz local</button></section>
    </section>
  </main>;
}
