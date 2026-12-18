'use client';
import {useState} from 'react';
import {registerFunding,reverseFunding} from '@/app/(dashboard)/finanzas/company-actions';
import {FormDialog} from '@/components/ui/form-dialog';
import {Field,Input,Select} from '@/components/ui/input';
import {businessToday} from '@/lib/calc/business-date';
interface Account{id:string;nombre:string}
interface Loan{id:string;acreedor:string;saldo:string|number}
export function FundingForm({accounts,loans}:{accounts:Account[];loans:Loan[]}){
 const [kind,setKind]=useState('APORTE');
 return <FormDialog title="Registrar capital" trigger="Registrar aporte, retiro o préstamo" action={registerFunding}>
  <Field label="Operación"><Select name="tipo" value={kind} onChange={event=>setKind(event.target.value)}>
   <option value="APORTE">Aporte del dueño</option><option value="RETIRO">Retiro del dueño</option>
   <option value="PRESTAMO">Recibir préstamo</option><option value="CAPITAL">Pagar capital e interés</option>
  </Select></Field>
  <Field label="Cuenta"><Select name="cuenta_id" required>{accounts.map(account=><option key={account.id} value={account.id}>{account.nombre}</option>)}</Select></Field>
  <Field label="Importe de capital (ARS)"><Input name="monto" type="number" min="0.01" step="0.01" required/></Field>
  <Field label="Fecha"><Input name="fecha" type="date" defaultValue={businessToday()} required/></Field>
  <Field label="Motivo"><Input name="motivo" maxLength={300} required/></Field>
  {kind==='PRESTAMO'&&<>
   <Field label="Acreedor"><Input name="acreedor" required/></Field>
   <Field label="Vencimiento del préstamo"><Input name="vencimiento" type="date" min={businessToday()} required/></Field>
  </>}
  {kind==='CAPITAL'&&<>
   <Field label="Préstamo"><Select name="financiamiento_id" required>{loans.filter(loan=>Number(loan.saldo)>0).map(loan=><option key={loan.id} value={loan.id}>{loan.acreedor} · pendiente {loan.saldo}</option>)}</Select></Field>
   <Field label="Intereses pagados (ARS)"><Input name="interes" type="number" min="0" step="0.01" defaultValue="0"/></Field>
  </>}
  <p>El capital se registra en caja y deuda. Los intereses generan su gasto y pago vinculados.</p>
 </FormDialog>;
}

export function FundingCorrection({id}:{id:string}){
 return <FormDialog title="Revertir movimiento de capital" trigger="Revertir" action={reverseFunding}>
  <input type="hidden" name="id" value={id}/>
  <Field label="Fecha de corrección"><Input name="fecha" type="date" defaultValue={businessToday()} required/></Field>
  <Field label="Motivo de corrección"><Input name="motivo" required maxLength={300}/></Field>
  <p>Se conservan el movimiento original y su contrapartida, incluidos los intereses vinculados.</p>
 </FormDialog>;
}
