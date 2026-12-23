import Link from 'next/link';
import {Section} from '@/components/ui/section';
import {fmtARS,fmtDate,fmtNum} from '@/lib/calc/format';
import type {ManagementProps} from './types';
import {tradeComparison} from '@/lib/calc/trade-comparison';
export function Projections({p}:{p:ManagementProps}){return <Section title="Planificado frente a realizado" description="Comparación por línea vinculada desde Movimientos. Las operaciones aún no registradas se mantienen pendientes; no se supone que se realizaron.">
 {p.lineas.map(l=>{
  const real=p.reales.find(d=>d.id===l.movimiento_id);
  const comparison=real?tradeComparison(l,real):null;
  return <div key={l.id} className="mb-3 rounded border p-3 text-sm">
   <strong>{p.escenarios.find(e=>e.id===l.escenario_id)?.nombre} · {l.tipo} · {l.categoria}</strong>
   <p>Plan: {l.mes} · {l.cabezas} cabezas · {fmtNum(l.kg==null?null:l.kg*l.cabezas)} kg vivos · {fmtARS(l.monto)}</p>
   {real&&comparison?<>
    <p>Real: {fmtDate(real.fecha)} · {real.cabezas??'—'} cabezas · {fmtARS(Number(real.monto))}</p>
    <p>Kg vivos: {fmtNum(real.kg)} · kg facturados: {fmtNum(real.kg_facturados==null?null:Number(real.kg_facturados))}</p>
    <p>Precio por kg facturado: {fmtARS(comparison.invoicePrice)} · retorno por kg vivo: {fmtARS(comparison.livePrice)} · por cabeza: {fmtARS(comparison.headPrice)}</p>
    <p>Desvío de cabezas: {real.cabezas==null?'—':real.cabezas-l.cabezas} · kg vivos: {fmtNum(comparison.kgDifference)} · retorno/kg vivo: {fmtARS(comparison.priceDifference)}</p>
    <p>Desvío de importe: {fmtARS(comparison.amountDifference)}</p>
   </>:<Link className="underline" href={`/movimientos?linea=${l.id}`}>{l.movimiento_id?'Ver operación fuera del corte seleccionado':'Registrar operación real'}</Link>}
  </div>;
 })}
 {!p.lineas.length&&<Link href="/proyeccion/plan" className="underline">Crear un plan de compras y ventas</Link>}
 </Section>;}
