import {it,expect} from 'vitest';
import {budgetSchema,compareBudget,type Budget} from './budget';
import type {MovimientoFinanciero} from '@/lib/db/types';
const budget:Budget={id:'plan',parent_id:null,titulo:'Venta',lote_id:null,notas:'Referencia',fecha:1,
 lineas:[{mes:'2026-10',tipo:'INGRESO',categoria:'VENTA',unidad:'KG',cantidad:'100',precio:'10',monto:'1000'}]};
const record=(extra:Partial<MovimientoFinanciero>):MovimientoFinanciero=>({id:'sale',tipo:'INGRESO',categoria:'VENTA',monto:1320,
 fecha:Date.parse('2026-10-02T12:00:00-03:00'),lote_id:null,animal_id:null,descripcion:null,comprobante:null,dte_numero:null,
 cabezas:1,kg:125,kg_facturados:120,categoria_animal:null,renspa_destino:null,dte_estado:null,fecha_cobro:null,cobrado:false,created_at:1,updated_at:1,...extra});
it('splits a 320 ARS variance into 200 volume and 120 price using billed kilograms',()=>{
 const result=compareBudget(budget,[record({})]);
 expect(result.lines[0]).toMatchObject({actual:1320,variance:320,quantity:120,volume:200,price:120});
 expect(result.unplanned).toHaveLength(0);
});
it('keeps missing physical data unknown and exposes expenses without a planned bucket',()=>{
 const result=compareBudget(budget,[record({kg:null,kg_facturados:null}),record({id:'health',tipo:'GASTO',categoria:'SANIDAD',monto:50})]);
 expect(result.lines[0]).toMatchObject({quantity:null,volume:null,price:null,variance:320});
 expect(result.unplanned.map(row=>row.id)).toEqual(['health']);
});
it('rejects duplicate matching buckets and a direct amount with a misleading quantity',()=>{
 const input={titulo:'Plan',notas:'Criterio',lineas:budget.lineas};
 expect(budgetSchema.safeParse({...input,lineas:[...input.lineas,...input.lineas]}).success).toBe(false);
 expect(budgetSchema.safeParse({...input,lineas:[{...input.lineas[0],unidad:'IMPORTE',cantidad:'2'}]}).success).toBe(false);
});
