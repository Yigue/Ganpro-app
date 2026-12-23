import {it,expect} from 'vitest';
import type {EscenarioLinea} from '@/lib/db/types-planning';
import type {MovimientoFinanciero} from '@/lib/db/types';
import {tradeComparison} from './trade-comparison';
it('distinguishes the invoiced price from return per live kg after shrink',()=>{
 const plan={kg:500,cabezas:2,precio_kg:100,monto:100000} as EscenarioLinea;
 const real={kg:1000,kg_facturados:970,monto:97000,modalidad_precio:'KG',cabezas:2} as MovimientoFinanciero;
 expect(tradeComparison(plan,real)).toMatchObject({plannedKg:1000,livePrice:97,invoicePrice:100,kgDifference:0,priceDifference:-3,amountDifference:-3000});
});
it('retains unknown plan measurements and the unit of a per-head sale',()=>{
 const plan={kg:null,cabezas:2,precio_kg:null,monto:null} as EscenarioLinea;
 const real={kg:null,kg_facturados:null,monto:1000,modalidad_precio:'CABEZA',cabezas:2} as MovimientoFinanciero;
 expect(tradeComparison(plan,real)).toMatchObject({kgDifference:null,priceDifference:null,amountDifference:null,invoicePrice:null,headPrice:500});
});
