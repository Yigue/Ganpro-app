import {Assets} from '@/components/finanzas/assets';
import Link from 'next/link';
import {getLedger} from '@/lib/db/ledger';
import {selectAll} from '@/lib/db/client';
import {getSessionPerfil} from '@/lib/db/auth';
import {businessToday} from '@/lib/calc/business-date';
import {PageHeader,Section} from '@/components/ui/section';
import {FundingForm,FundingCorrection} from '@/components/finanzas/funding-form';
import {fmtARS,fmtDate} from '@/lib/calc/format';
export default async function CompanyPage(){
 const [ledger,loans,profile,movements,assets,events,parties]=await Promise.all([getLedger(businessToday().slice(0,7)),selectAll('financiamientos'),getSessionPerfil(),selectAll('movimientos_capital'),selectAll('activos_empresa'),selectAll('activo_eventos'),selectAll('terceros')]);
 return <>
  <PageHeader title="Capital y financiamiento" description="Aportes y retiros del dueño, capital de préstamos e intereses."
   actions={profile?.rol==='admin'&&<FundingForm accounts={ledger.cuentas} loans={loans.filter(loan=>!loan.anulado_en)}/>}/>
  <Link href="/finanzas" className="underline">Volver a caja y obligaciones</Link>
  <Section title="Préstamos">
   {loans.map(loan=><div key={loan.id} className="border-b py-3">
    <p className="font-medium">{loan.acreedor}{loan.anulado_en ? ' · Anulado' : ''}</p>
    <p>Capital recibido {fmtARS(Number(loan.principal))} · pendiente {fmtARS(Number(loan.saldo))}</p>
    <p>Vencimiento {fmtDate(loan.vencimiento)}</p>
   </div>)}
   {!loans.length&&<p>Registrá un préstamo para seguir su capital pendiente.</p>}
  </Section>
 <Assets assets={assets} events={events} parties={parties} editable={profile?.rol==='admin'}/>
 <Section title="Movimientos de capital">{movements.map(movement=><div key={movement.id} className="flex flex-wrap justify-between gap-3 border-b py-3"><p>{movement.tipo} · {fmtARS(Number(movement.capital))} · intereses {fmtARS(Number(movement.interes))}{movement.anulado_en?' · Revertido':''}</p>{profile?.rol==='admin'&&!movement.anulado_en&&<FundingCorrection id={movement.id}/>}</div>)}</Section>
 </>;
}
