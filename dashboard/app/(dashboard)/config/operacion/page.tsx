import {HistoricalReview} from '@/components/config/historical-review';
import Link from 'next/link';
import {notFound} from 'next/navigation';
import {getSessionPerfil} from '@/lib/db/auth';
import {selectAll,getAnimals,getLotes} from '@/lib/db/client';
import {getOperationsStatus,reviewKind} from '@/lib/operations/status';
import {PageHeader,Section} from '@/components/ui/section';
import {OperationalReview} from '@/components/config/operational-review';
import {fmtDate} from '@/lib/calc/format';
const labels={PESO:'Procedencia de pesos',ALTA:'Origen de animales',SANIDAD:'Destinatarios sanitarios',FINANZAS:'Adopción financiera'};
export default async function OperationsPage({searchParams}:{searchParams:Promise<{tipo?:string;despues?:string}>}){
 const profile=await getSessionPerfil();if(profile?.rol!=='admin')notFound();
 const params=await searchParams,kind=reviewKind.safeParse(params.tipo??'PESO');
 if(!kind.success||(params.despues?.length??0)>200)return <p role="alert">Filtro inválido. <Link href="/config/operacion">Volver al diagnóstico</Link></p>;
 const [data,users,animals,lotes]=await Promise.all([getOperationsStatus(kind.data,params.despues??''),selectAll('perfiles'),kind.data==='SANIDAD'?getAnimals():Promise.resolve([]),kind.data==='SANIDAD'?getLotes():Promise.resolve([])]);
 return <>
  <PageHeader title="Operación y conciliación" description={`Contrato ${data.version} · diagnóstico al ${fmtDate(data.fecha)}`}/>
  <Link href="/config" className="underline">Configuración y autorización de teléfonos</Link>
  <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">{reviewKind.options.map(key=><Link className="rounded border p-3" key={key} href={'?tipo='+key}><p>{labels[key]}</p><strong>{data.totales[key]??0} pendientes</strong></Link>)}</div>
  <Section title={labels[kind.data]} description="Hasta 50 registros por página. Las diferencias siguen visibles hasta corregirlas con respaldo.">
   {data.filas.map(row=>{
    const review=data.revisiones.find(item=>item.tipo===row.tipo&&item.registro_id===row.id);
    return <div data-review-id={row.id} key={row.id} className="border-b py-3"><p className="font-medium">{row.identificacion??row.id} · {fmtDate(row.fecha)}</p><p>{row.detalle}</p>
     {row.animal_id&&<Link className="underline" href={'/stock/'+row.animal_id}>Abrir ficha e historial</Link>}
     {row.tipo==='FINANZAS'&&<Link className="underline" href="/finanzas">Conciliar comprobante anterior</Link>}
     {row.tipo==='SANIDAD'&&<Link className="underline" href="/sanidad">Revisar aplicación y respaldo</Link>}
     {review&&<p>{review.estado} · {users.find(user=>user.id===review.responsable_id)?.nombre??'Responsable asignado'} · {review.notas}</p>}
     <HistoricalReview record={row} animals={animals} lotes={lotes}/>
     <OperationalReview record={row} review={review} users={users}/>
    </div>;
   })}
   {!data.filas.length&&<p>Sin registros pendientes para esta página.</p>}
   {data.filas.length===50&&<Link className="mt-3 inline-block underline" href={'?tipo='+kind.data+'&despues='+encodeURIComponent(data.filas.at(-1)!.id)}>Siguientes 50</Link>}
  </Section>
  <Section title="Teléfonos autorizados" description="Último intercambio confirmado por el servidor; las capturas que siguen sin conexión sólo se conocen en el teléfono.">
   {data.dispositivos.map(device=><p className="border-b py-2" key={device.id}>{device.nombre} · {device.revocado_en?'Revocado':'Autorizado'} · {device.ultimo_intercambio?fmtDate(device.ultimo_intercambio)+' · '+device.ultima_accion:'Sin intercambio registrado desde esta actualización'}</p>)}
  </Section>
  <Section title="Últimas operaciones confirmadas" description="Referencias y operadores; no se muestran credenciales, SQL ni contenido privado de los recibos.">
   {data.recibos.map(receipt=><p className="break-words border-b py-2 text-sm" key={receipt.id}>{receipt.command} · {fmtDate(Date.parse(receipt.created_at))} · {users.find(user=>user.id===receipt.actor_id)?.nombre??'Operador'} · referencia {receipt.id}</p>)}
   <p className="mt-3 text-sm">Los errores técnicos se investigan por su referencia en los logs del servidor. Una operación rechazada no aparece como confirmada aquí.</p>
  </Section>
  <Section title="Seguimiento de otras revisiones">{data.revisiones.filter(review=>!data.filas.some(row=>row.tipo===review.tipo&&row.id===review.registro_id)).map(review=><div className="border-b py-3" key={review.id}><p>{review.tipo} · {review.registro_id} · {review.estado} · {review.notas}</p><OperationalReview resolved record={{id:review.registro_id,tipo:review.tipo,animal_id:null,identificacion:null,fecha:data.fecha,detalle:"Revisión",expected_version:0}} review={review} users={users}/></div>)}</Section>
 </>;
}
