import Link from 'next/link';
import {selectAll,getLotes,getMovimientosFinancieros} from '@/lib/db/client';
import {getSessionPerfil} from '@/lib/db/auth';
import {PageHeader,Section} from '@/components/ui/section';
import {BudgetForm} from '@/components/finanzas/budget-form';
import {compareBudget} from '@/lib/finance/budget';
import {fmtARS,fmtDate} from '@/lib/calc/format';
export default async function BudgetPage(){
 const [budgets,lotes,records,profile]=await Promise.all([selectAll('presupuestos_empresa',{order:'fecha',ascending:false}),getLotes(),getMovimientosFinancieros(),getSessionPerfil()]);
 return <>
  <PageHeader title="Presupuesto y desvíos" description="Plan y hechos devengados, con las mismas fuentes que el análisis económico."
   actions={profile?.rol==='admin'&&<BudgetForm lotes={lotes}/>}/>
  <Link className="underline" href="/finanzas">Volver a finanzas</Link>
  {budgets.map(budget=>{
   const comparison=compareBudget(budget,records);
   return <div id={'presupuesto-'+budget.id} key={budget.id}><Section title={budget.titulo} description={`${fmtDate(budget.fecha)} · ${lotes.find(l=>l.id===budget.lote_id)?.nombre??'Empresa completa'}`}>
    <p className="whitespace-pre-wrap">{budget.notas}</p>
    {budget.parent_id&&<Link href={'#presupuesto-'+budget.parent_id} className="underline">Versión anterior</Link>}
    <div className="mt-3 grid gap-3 md:grid-cols-2">{comparison.lines.map((line,index)=><div key={index} className="rounded border p-3 text-sm">
     <p className="font-medium">{line.mes} · {line.tipo} · {line.categoria}</p>
     <p>Plan {fmtARS(Number(line.monto))} · registrado {fmtARS(line.actual)} · desvío {fmtARS(line.variance)}</p>
     <p>{line.quantity==null?'Sin desglose físico comparable; no se supone volumen cero.':`Volumen real ${line.quantity} ${line.unidad} · efecto volumen ${fmtARS(line.volume)} · efecto precio ${fmtARS(line.price)}`}</p>
     <details><summary className="cursor-pointer underline">Ver {line.records.length} registros de origen</summary>{line.records.map(row=><p key={row.id}><Link className="underline" href={row.id.includes(':')?'/costos':'/finanzas#documento-'+row.id}>{row.descripcion??row.categoria} · {fmtARS(row.monto)}</Link></p>)}</details>
    </div>)}</div>
    <details className="mt-3"><summary className="cursor-pointer underline">Registros sin partida presupuestada: {comparison.unplanned.length}</summary>{comparison.unplanned.map(row=><p key={row.id}>{fmtDate(row.fecha)} · {row.categoria} · {fmtARS(row.monto)}</p>)}</details>
    {profile?.rol==='admin'&&!budgets.some(next=>next.parent_id===budget.id)&&<div className="mt-3"><BudgetForm lotes={lotes} previous={budget}/></div>}
   </Section></div>;
  })}
  {!budgets.length&&<p>Creá un presupuesto con las categorías que usás en tus comprobantes. Se mostrarán también los movimientos sin partida asignada.</p>}
 </>;
}
