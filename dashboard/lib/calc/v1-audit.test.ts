import {it,expect} from 'vitest';
import {assetExpenses} from './assets';
import {entregasPorPotrero} from './nutricion';
import {totalEV} from './stock';
import {DAY_MS} from './fechas';
import type {Animal,PotreroFeedingLog} from '@/lib/db/types';
it('preserves monthly depreciation cents and does not generate cash postings',()=>{
 const asset={id:'asset',nombre:'Instalación',valor_origen:'1000',valor_residual:'0',vida_util_meses:3,primer_mes:'2026-01',notas:null,created_at:0};
 const rows=assetExpenses([asset],new Date('2026-04-01T00:00:00-03:00').getTime());
 expect(rows.map(row=>row.monto)).toEqual([333.33,333.33,333.34]);
 expect(rows.every(row=>row.categoria==='AMORTIZACION'&&row.id.startsWith('amortizacion:'))).toBe(true);
});
it('retains dry matter captured at delivery after changing the ration formula',()=>{
 const log={id:'delivery',potrero_id:'p',racion_id:'r',fecha:DAY_MS,cantidad_kg:100,kg_materia_seca:80,costo_total:200,notas:null,created_at:0,updated_at:0} satisfies PotreroFeedingLog;
 const formula=new Map([['r',{msPct:50,costoKg:9,totalPct:100}]]);
 expect(entregasPorPotrero([log],formula,0)[0]).toMatchObject({kg:100,kgMS:80,costo:200});
 expect(entregasPorPotrero([{...log,kg_materia_seca:undefined}],formula,0)[0].kgMS).toBeNull();
});
it('keeps an unknown category coefficient unavailable',()=>{
 expect(totalEV([{categoria:'Desconocida'} as Animal],[])).toBeNull();
});
