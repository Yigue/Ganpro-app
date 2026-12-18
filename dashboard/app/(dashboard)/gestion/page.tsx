import {Counterparties} from '@/components/gestion/counterparties';
import {QuickOperations} from '@/components/gestion/quick-operations';
import {getCategoriasConfig} from '@/lib/db/client';
import {ManagementOverview} from '@/components/gestion/overview';
import Link from 'next/link';
import {PageHeader} from '@/components/ui/section';
import {Supplies} from '@/components/gestion/supplies';
import {Reproduction} from '@/components/gestion/reproduction';
import {Grazing} from '@/components/gestion/grazing';
import {Closings} from '@/components/gestion/closings';
import {Banking} from '@/components/gestion/banking';
import {Projections} from '@/components/gestion/projections';
import {Documents} from '@/components/gestion/documents';
import type {ManagementProps} from '@/components/gestion/types';
import {getManagement} from '@/lib/management/data';
import {getAnimals,getLotes,getPotreros,getSuplementos,getCatalogo,selectAll} from '@/lib/db/client';
import {getLedger,unusedLedger} from '@/lib/db/ledger';
import {businessToday} from '@/lib/calc/business-date';
import {getSessionPerfil,canEdit} from '@/lib/db/auth';
export const metadata={title:'Gestión integrada'};
export default async function Page({searchParams}:{searchParams:Promise<{vista?:string}>}){
 const params=await searchParams;
 const views=['resumen','insumos','reproduccion','pastoreo','inventarios','bancos','documentos','planes','terceros'];
 const view=views.includes(params.vista??'')?params.vista!:'resumen';
 const month=businessToday().slice(0,7);
 const sections: Record<string,string[]>={resumen:['insumos','partidas','consumos','ciclos','pastoreo','cierres','bancos','extractos','documentos'],insumos:['insumos','partidas','consumos'],reproduccion:['ciclos'],pastoreo:['pastoreo'],inventarios:['cierres'],bancos:['bancos','extractos'],documentos:['documentos'],planes:[],terceros:[]};
 const needLedger=['resumen','insumos','bancos','documentos'].includes(view);
 const [data,animals,lotes,potreros,suplementos,catalogo,servicios,ledger,perfil,lineas,escenarios,reales]=await Promise.all([
  getManagement(sections[view]??sections.resumen),getAnimals(),getLotes(),getPotreros(),getSuplementos(),getCatalogo(),selectAll('servicios'),
  needLedger?getLedger(month):Promise.resolve(unusedLedger(month)),getSessionPerfil(),
  view==='planes'?selectAll('escenario_lineas'):Promise.resolve([]),
  view==='planes'?selectAll('escenarios'):Promise.resolve([]),
  view==='planes'?selectAll('movimientos_financieros',{filter:q=>q.is('anulado_en',null)}):Promise.resolve([]),
 ]);
 const categorias=await getCategoriasConfig();
 const p:ManagementProps={data,animals,lotes,potreros,suplementos,catalogo,servicios,ledger,lineas,escenarios,reales,editable:canEdit(perfil?.rol),admin:perfil?.rol==='admin'};
 const tabs=[['resumen','Inicio de gestión'],['insumos','Insumos'],['reproduccion','Reproducción'],['pastoreo','Pastoreo'],['inventarios','Inventarios'],['bancos','Bancos'],['terceros','Clientes y proveedores'],['documentos','Comprobantes'],['planes','Plan vs. real']];
 const parties=await selectAll('terceros',{order:'nombre'});
 const active=view;
 return <><PageHeader title="Gestión integrada" description="Conexiones entre el campo, las existencias y la administración."/><nav aria-label="Módulos de gestión" className="flex flex-wrap gap-2">{tabs.map(([key,label])=><Link key={key} href={`/gestion?vista=${key}`} aria-current={active===key?'page':undefined} className={`rounded border px-3 py-2 text-sm ${active===key?'bg-primary text-primary-foreground':''}`}>{label}</Link>)}</nav>
 {active==='resumen'&&<><QuickOperations p={p} categorias={categorias}/><ManagementOverview/></>}
 {active==='terceros'&&<Counterparties rows={parties} editable={p.editable}/>}{active==='insumos'&&<Supplies p={p}/>}{active==='reproduccion'&&<Reproduction p={p}/>}{active==='pastoreo'&&<Grazing p={p}/>}{active==='inventarios'&&<Closings p={p}/>}{active==='bancos'&&<Banking p={p}/>}{active==='documentos'&&<Documents p={p}/>}{active==='planes'&&<Projections p={p}/>}
 </>;
}
