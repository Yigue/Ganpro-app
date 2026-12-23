import {randomUUID} from 'node:crypto';
import {logFailure} from '@/lib/commands/events';
import {NextResponse} from 'next/server';
import {getSessionPerfil} from '@/lib/db/auth';
import {selectOne} from '@/lib/db/client';
import {z} from 'zod';
export async function GET(_request:Request,{params}:{params:Promise<{id:string}>}){
 const requestId=randomUUID();
 try {
 const profile=await getSessionPerfil();
 if(!profile||profile.aprobado===false)return NextResponse.json({error:'Acceso requerido'},{status:403});
 const {id}=await params;
 if(!z.string().uuid().safeParse(id).success)return NextResponse.json({error:'Identificador inválido'},{status:400});
 const row=await selectOne('investigaciones',id);
 if(!row)return NextResponse.json({error:'Análisis no encontrado'},{status:404});
 return NextResponse.json(row,{headers:{'Content-Disposition':'attachment; filename="analisis-'+id+'.json"','Cache-Control':'private, no-store'}});
 }catch(error){logFailure(error,requestId,'analysis.export');return NextResponse.json({error:'No pudimos exportar el análisis.',requestId},{status:503});}
}
