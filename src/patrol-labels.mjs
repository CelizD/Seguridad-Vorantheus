import QRCode from "qrcode";
import {createHash} from "node:crypto";
import {isUuid} from "./identity.mjs";
import {pointQrPayload,normalizePointCode,validPatrolName,validOrderedPoints,MAX_PRINT_LABELS} from "./patrol.mjs";
export const LABELS_PER_PAGE=6;
const printScript='document.getElementById("print").addEventListener("click",()=>window.print());';
export const labelCsp="default-src 'none'; img-src data:; style-src 'unsafe-inline'; script-src 'sha256-"+createHash("sha256").update(printScript).digest("base64")+"'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'";
export function escapeLabel(value){return String(value).replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));}
export async function patrolQrPng(code){return QRCode.toDataURL(pointQrPayload(code),{width:384,margin:4,errorCorrectionLevel:"Q",color:{dark:"#000000",light:"#ffffff"}});}
const css=`
*{box-sizing:border-box}body{margin:0;background:#edf2f6;color:#132238;font:15px Arial,Helvetica,sans-serif}
.toolbar{position:sticky;top:0;background:#102b42;color:white;padding:16px 24px;display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap}
.toolbar h1{font-size:20px;margin:0}.toolbar p{margin:5px 0;font-size:13px;color:#c6d4df}.toolbar a,.toolbar button{display:inline-block;border:1px solid #d2dfe5;border-radius:7px;padding:11px 14px;text-decoration:none;font:inherit;font-weight:700;cursor:pointer;color:white;background:transparent}
.toolbar button{background:#0c6a7c;border-color:#0c6a7c}.pages{display:grid;gap:20px;max-width:850px;margin:24px auto;padding:0 12px}.sheet{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:10px;background:white;padding:12px;border-radius:10px}
.label{border:1px dashed #94a2ae;border-radius:6px;display:flex;flex-direction:column;align-items:center;justify-content:space-between;gap:5px;text-align:center;padding:12px;min-width:0;break-inside:avoid;page-break-inside:avoid}
.brand{font-size:10px;font-weight:bold;color:#293c49;text-transform:uppercase;letter-spacing:.06em}.qr{display:block;width:min(100%,180px);height:auto;aspect-ratio:1;image-rendering:pixelated;flex-shrink:0}.point-code{font-size:20px;font-weight:800;overflow-wrap:anywhere}.point-name{font-size:14px;line-height:1.22;overflow-wrap:anywhere}.download{font-size:12px;color:#0c6a7c}
@media(max-width:480px){.pages{padding:0 8px}.sheet{gap:6px;padding:5px}.label{padding:6px}.point-code{font-size:15px}.point-name{font-size:12px}}
@page{size:A4 portrait;margin:12mm}
@media print{body{margin:0;background:white;color:black;-webkit-print-color-adjust:exact;print-color-adjust:exact}.toolbar,.download{display:none!important}.pages{display:block;max-width:none;margin:0;padding:0}.sheet{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));grid-auto-rows:85mm;gap:4mm;padding:0;border-radius:0;break-after:page;page-break-after:always}.sheet:last-child{break-after:auto;page-break-after:auto}.label{height:85mm;border:0.3mm dashed #555;border-radius:0;padding:4mm;gap:1.5mm;justify-content:center}.brand{font-size:9pt;letter-spacing:.035em}.qr{width:42mm;height:42mm;max-width:100%}.point-code{font-size:13pt;line-height:1.15}.point-name{font-size:10pt;line-height:1.15}.label .point-code,.label .point-name{max-width:100%}}
`;
export async function renderPatrolLabelSheet(rows,siteId){
 if(!isUuid(siteId)||!Array.isArray(rows)||!validOrderedPoints(rows.map(r=>r?.point_id),MAX_PRINT_LABELS))throw Error("Invalid print selection");
 const labels=[];
 for(const row of rows){
  if(!row||normalizePointCode(row.point_code)!==row.point_code||!validPatrolName(row.name)||!isUuid(row.code)||typeof row.site_name!=="string")throw Error("Invalid label");
  const png=await patrolQrPng(row.code);
  labels.push('<article class="label"><div class="brand">Seguridad Vorantheus</div><img class="qr" src="'+png+'" width="384" height="384" alt="QR de '+escapeLabel(row.point_code)+'"><div class="point-code">'+escapeLabel(row.point_code)+'</div><div class="point-name">'+escapeLabel(row.name)+'</div><a class="download" download="'+escapeLabel(row.point_code)+'.png" href="'+png+'">Descargar QR PNG</a></article>');
 }
 const pages=[];
 for(let i=0;i<labels.length;i+=LABELS_PER_PAGE)pages.push('<section class="sheet">'+labels.slice(i,i+LABELS_PER_PAGE).join("")+'</section>');
 return '<!doctype html><html lang="es-MX"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Etiquetas QR | Seguridad Vorantheus</title><style>'+css+'</style></head><body><header class="toolbar"><div><h1>Etiquetas QR · '+escapeLabel(rows[0].site_name)+'</h1><p>'+rows.length+' puntos · '+pages.length+' hoja(s) A4. Imprime al 100 %, sin encabezados ni pies del navegador.</p></div><div><a href="/account/patrols/print?site='+siteId+'">Volver</a> <button id="print" type="button">Imprimir / guardar PDF</button></div></header><main class="pages">'+pages.join("")+'</main><script>'+printScript+'</script></body></html>';
}
