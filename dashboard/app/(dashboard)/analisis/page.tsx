import Link from 'next/link';
import {selectAll,getLotes} from '@/lib/db/client';
import {getSessionPerfil,canEdit} from '@/lib/db/auth';
import {PageHeader,Section} from '@/components/ui/section';
import {fmtDate} from '@/lib/calc/format';
import {AnalysisForm} from '@/components/analisis/analysis-form';
export default async function AnalysisPage(){
 const [rows,lotes,profile]=await Promise.all([selectAll('investigaciones',{order:'fecha',ascending:false}),getLotes(),getSessionPerfil()]);
 return <>
  <PageHeader title="Preguntas y análisis guardados" description="Cortes reproducibles, método, fuentes, supuestos y conclusiones."
   actions={canEdit(profile?.rol)&&<AnalysisForm lotes={lotes}/>}/>
  <div className="flex flex-wrap gap-3"><Link href="/finanzas/analisis" className="underline">Análisis económico</Link><Link href="/proyeccion/negocio" className="underline">Comparar vender o recriar</Link></div>
  {rows.map(row=><div id={'analisis-'+row.id} key={row.id}><Section title={row.titulo} description={fmtDate(row.fecha)}>
   <p className="whitespace-pre-wrap">{row.pregunta}</p><p className="mt-3 whitespace-pre-wrap">{row.metodo}</p>
   {row.parent_id&&<Link className="underline" href={'#analisis-'+row.parent_id}>Ver versión anterior</Link>}
   <p className="mt-3 whitespace-pre-wrap">{row.conclusion}</p>
   <p className="mt-3">Supuestos declarados: {row.supuestos.descripcion??'Sin supuestos adicionales'}</p>
   <ul>{row.fuentes.map((source,index)=><li key={index}><a className="underline" href={source.url} target="_blank" rel="noreferrer">{source.titulo}</a></li>)}</ul>
   <div className="mt-4 flex flex-wrap gap-3"><a className="underline" href={'/api/analisis/'+row.id}>Exportar corte, datos y fuentes</a><Link href="/movimientos" className="underline">Preparar una operación</Link></div>
   {canEdit(profile?.rol)&&!rows.some(next=>next.parent_id===row.id)&&<div className="mt-3"><AnalysisForm lotes={lotes} previous={row}/></div>}
  </Section></div>)}
 </>;
}
