export function receiptLink(command:string,id:string|undefined):string|undefined {
 if(!id)return undefined;
 const safe=encodeURIComponent(id);
 if(['stock.save','stock.weight-review','stock.weight-discard','stock.opening-review','stock.movement-reverse','repro.birth-reverse','repro.birth','repro.parentage'].includes(command))return '/stock/'+safe;
 if(command==='map.save'||command==='config.paddock')return '/mapa?potrero='+safe;
 if(command==='analysis.save')return '/analisis?id='+safe+'#analisis-'+safe;
 if(command==='counterparty.save')return '/gestion?vista=terceros&tercero='+safe+'#tercero-'+safe;
 if(['finance.offset','finance.offset-reverse','finance.retention-use'].includes(command))return '/finanzas#compensacion-'+safe;
 if(command==='budget.save')return '/finanzas/presupuesto#presupuesto-'+safe;
 if(command==='repro.acquired')return '/gestion?vista=reproduccion#ciclo-'+safe;
 if(command.startsWith('company.'))return '/finanzas/empresa';
 if(command==='stock.movement'||command.startsWith('finance.'))return '/finanzas?documento='+safe+'#documento-'+safe;
 return undefined;
}
