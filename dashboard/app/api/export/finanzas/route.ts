import {randomUUID} from 'node:crypto';
import {getSessionPerfil} from '@/lib/db/auth';
import {getLedger} from '@/lib/db/ledger';
import {monthSchema} from '@/lib/db/ledger-types';
import {businessToday} from '@/lib/calc/business-date';
import {csvFile} from '@/lib/calc/csv-export';
import {publicFailure} from '@/lib/commands/errors';
import {logFailure} from '@/lib/commands/events';
export async function GET(request:Request){
 const requestId=randomUUID();const headers={'X-Request-Id':requestId,'Cache-Control':'no-store'};
 try{
  const profile=await getSessionPerfil();if(!profile)return Response.json({error:'Iniciá sesión',requestId},{status:401,headers});
  const month=monthSchema.safeParse(new URL(request.url).searchParams.get('mes'));if(!month.success)return Response.json({error:'Período inválido',requestId},{status:400,headers});
  const data=await getLedger(month.data);if(data.documentos.length+data.asientos.length+data.compensaciones.length>10000)return Response.json({error:'La exportación supera 10.000 registros. Acotá el período.',requestId},{status:400,headers});
  const rows:unknown[][]=[
   ['Tipo','Fecha / corte','Concepto','Importe ARS','Cancelado total','Pendiente','Compensado sin caja','Cobros/pagos y saldo anterior declarado','Referencia'],
   ...Object.entries(data.totales).map(([key,value])=>['Resumen',data.mes,key,value,'','','','','']),
   ...data.cuentas.map(account=>['Cuenta',data.mes,account.nombre,account.saldo,'','','','',account.id]),
   ...data.documentos.map(doc=>[doc.tipo,businessToday(new Date(doc.fecha)),doc.descripcion??doc.categoria,doc.monto,doc.pagado,doc.pendiente,doc.compensado??'0',doc.pagado_caja??doc.pagado,doc.id]),
   ...data.asientos.filter(entry=>businessToday(new Date(entry.fecha)).slice(0,7)===data.mes).map(entry=>[entry.transferencia_id?'Transferencia':entry.reversa_de?'Reversión':'Cobro / pago',businessToday(new Date(entry.fecha)),data.cuentas.find(account=>account.id===entry.cuenta_id)?.nombre,entry.monto,'','','','',entry.id]),
   ...data.compensaciones.map(row=>['Deducción '+row.tipo,businessToday(new Date(row.fecha)),row.concepto+(row.anulado_en?' · revertida '+businessToday(new Date(row.anulado_en)):''),row.monto,'','','','',row.comprobante+' · '+row.id]),
  ];
  return new Response(csvFile(rows),{headers:{...headers,'Content-Type':'text/csv;charset=utf-8','Content-Disposition':`attachment; filename="finanzas-${data.mes}.csv"`}});
 }catch(error){logFailure(error,requestId,'finance.export');return Response.json({...publicFailure(error),requestId},{status:503,headers});}
}
