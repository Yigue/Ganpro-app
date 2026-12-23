'use client';
import {useState} from 'react';
import {saveBudget} from '@/app/(dashboard)/finanzas/presupuesto/actions';
import {FormDialog} from '@/components/ui/form-dialog';
import {Field,Input,Select,Textarea} from '@/components/ui/input';
import {businessToday} from '@/lib/calc/business-date';
import type {Budget} from '@/lib/finance/budget';
import type {Lote} from '@/lib/db/types';
type Line=Budget['lineas'][number];
const empty=():Line=>({mes:businessToday().slice(0,7),tipo:'GASTO',categoria:'SANIDAD',unidad:'IMPORTE',cantidad:'1',precio:'',monto:'0'});
export function BudgetForm({lotes,previous}:{lotes:Lote[];previous?:Budget}){
 const [lines,setLines]=useState<Line[]>(previous?.lineas??[empty()]);
 const update=(index:number,change:Partial<Line>)=>setLines(rows=>rows.map((line,i)=>i===index?{...line,...change}:line));
 return <FormDialog title={previous?'Nueva versión del presupuesto':'Presupuesto de empresa / actividad'} trigger={previous?'Revisar presupuesto':'Crear presupuesto'} action={saveBudget}>
  {previous&&<input type="hidden" name="parent_id" value={previous.id}/>}
  <input type="hidden" name="lineas" value={JSON.stringify(lines)}/>
  <Field label="Nombre del presupuesto"><Input name="titulo" defaultValue={previous?.titulo} maxLength={200} required/></Field>
  <Field label="Actividad / lote"><Select name="lote_id" defaultValue={previous?.lote_id??''}><option value="">Toda la empresa</option>{lotes.map(lote=><option key={lote.id} value={lote.id}>{lote.nombre}</option>)}</Select></Field>
  <Field label="Criterios y supuestos"><Textarea name="notas" defaultValue={previous?.notas} maxLength={3000} required/></Field>
  {lines.map((line,index)=><fieldset key={index} className="grid gap-3 rounded border p-3 sm:grid-cols-2"><legend className="px-1 text-sm">Partida {index+1}</legend>
   <Field label="Mes"><Input type="month" value={line.mes} required onChange={e=>update(index,{mes:e.target.value})}/></Field>
   <Field label="Tipo"><Select value={line.tipo} onChange={e=>update(index,{tipo:e.target.value as Line['tipo']})}><option>INGRESO</option><option>GASTO</option></Select></Field>
   <Field label="Categoría económica"><Input value={line.categoria} placeholder="VENTA, SANIDAD, NUTRICION…" maxLength={100} required onChange={e=>update(index,{categoria:e.target.value.toUpperCase()})}/></Field>
   <Field label="Unidad"><Select value={line.unidad} onChange={e=>update(index,{unidad:e.target.value as Line['unidad'],cantidad:e.target.value==='IMPORTE'?'1':line.cantidad})}><option value="IMPORTE">Importe directo</option><option value="KG">Kg facturados</option><option>CABEZA</option></Select></Field>
   <Field label="Cantidad"><Input type="number" min="0.01" step={line.unidad==='CABEZA'?"1":"0.01"} value={line.cantidad} disabled={line.unidad==='IMPORTE'} required onChange={e=>update(index,{cantidad:e.target.value})}/></Field>
   <Field label={line.unidad==='IMPORTE'?'Importe (ARS)':'Precio unitario (ARS)'}><Input type="number" min="0.01" step="0.01" value={line.precio} required onChange={e=>update(index,{precio:e.target.value})}/></Field>
   {lines.length>1&&<button type="button" className="text-left text-sm underline" onClick={()=>setLines(rows=>rows.filter((_,i)=>i!==index))}>Quitar partida {index+1}</button>}
  </fieldset>)}
  <button type="button" className="rounded border px-3 py-2 text-sm" disabled={lines.length>=120} onClick={()=>setLines(rows=>[...rows,empty()])}>Agregar partida</button>
  <p>Importes devengados en ARS. Una partida por mes, tipo y categoría; el presupuesto no registra compras, ventas ni pagos.</p>
 </FormDialog>;
}
