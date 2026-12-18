export function receiptLink(command:string,id:string|undefined):string|undefined {
 if(!id)return undefined;
 const safe=encodeURIComponent(id);
 if(command==='stock.save'||command==='stock.weight-review')return '/stock/'+safe;
 if(command==='map.save'||command==='config.paddock')return '/mapa?potrero='+safe;
 if(command==='analysis.save')return '/analisis?id='+safe+'#analisis-'+safe;
 if(command==='counterparty.save')return '/gestion?vista=terceros&tercero='+safe+'#tercero-'+safe;
 if(command.startsWith('company.'))return '/finanzas/empresa';
 if(command==='stock.movement'||command.startsWith('finance.'))return '/finanzas?documento='+safe+'#documento-'+safe;
 return undefined;
}
