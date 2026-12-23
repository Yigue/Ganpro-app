import Link from 'next/link';
import {PageHeader,Section} from '@/components/ui/section';
import {Field,Input} from '@/components/ui/input';
import {Button} from '@/components/ui/button';
import {createClient} from '@/lib/supabase/server';
import {check} from '@/lib/db/actions';
export default async function SearchPage({searchParams}:{searchParams:Promise<{q?:string}>}){
 const query=(await searchParams).q?.trim().slice(0,80)??'';
 const client=await createClient();
 const valid=query.length>=2;
 const [visual,electronic,parties,documents]=valid?await Promise.all([
  client.from('animals').select('id,id_caravana,categoria,estado').ilike('id_caravana','%'+query+'%').limit(30),
  client.from('animals').select('id,id_caravana,categoria,estado').eq('rfid',query.toUpperCase()).limit(30),
  client.from('terceros').select('id,nombre,contacto').ilike('nombre','%'+query+'%').limit(30),
  client.from('documentos_comprobantes').select('id,nombre').ilike('nombre','%'+query+'%').limit(30),
 ]):[];
 const animals=[...new Map([...(visual?check(visual)??[]:[]),...(electronic?check(electronic)??[]:[])].map(animal=>[animal.id,animal])).values()];
 return <>
  <PageHeader title="Buscar en el establecimiento" description="Caravana, RFID exacto, cliente, proveedor o comprobante."/>
  <form className="flex flex-wrap gap-2"><Field label="Búsqueda"><Input name="q" minLength={2} maxLength={80} defaultValue={query} required/></Field><Button>Buscar</Button></form>
  {valid&&<>
   <Section title="Animales">{animals.map(animal=><p key={animal.id}><Link href={'/stock/'+animal.id} className="underline">{animal.id_caravana} · {animal.categoria} · {animal.estado}</Link></p>)}{!animals.length&&<p>Sin coincidencias.</p>}</Section>
   <Section title="Clientes y proveedores">{parties&&check(parties)?.map(party=><p key={party.id}><Link className="underline" href={'/gestion?vista=terceros&tercero='+party.id}>{party.nombre} · {party.contacto}</Link></p>)}</Section>
   <Section title="Comprobantes">{documents&&check(documents)?.map(document=><p key={document.id}><a className="underline" href={'/api/documentos/'+document.id}>{document.nombre}</a></p>)}</Section>
   <p className="text-sm">Hasta 30 coincidencias por fuente. Refiná la búsqueda para localizar un registro específico.</p>
  </>}
 </>;
}
