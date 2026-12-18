'use server';
import {z} from 'zod';
import {crearAccion,fechaOperacionMs,fechaVencimientoMs} from '@/lib/db/actions';
import {runOperation} from '@/lib/commands/rpc';
import {operationMessage} from '@/lib/commands/message';
import {amountSchema,daySchema,textSchema} from '@/lib/commands/finance-input';
export const registerFunding=crearAccion(z.object({
 tipo:z.enum(['APORTE','RETIRO','PRESTAMO','CAPITAL']),cuenta_id:textSchema,monto:amountSchema,
 fecha:daySchema,motivo:textSchema,acreedor:textSchema.optional(),vencimiento:daySchema.optional(),
 financiamiento_id:textSchema.optional(),interes:z.string().regex(/^\d{1,12}(\.\d{1,2})?$/).optional(),
}),async(data,client)=>operationMessage(await runOperation(client,'company.funding',{
 ...data,fecha:fechaOperacionMs(data.fecha),vencimiento:data.vencimiento?fechaVencimientoMs(data.vencimiento):undefined,
})),{name:'company.funding',roles:['admin'],revalidate:['/','/finanzas','/finanzas/empresa','/finanzas/analisis','/costos']});
export const saveCounterparty=crearAccion(z.object({
 id:z.string().optional(),expected_version:z.coerce.number().optional(),
 nombre:z.string().trim().min(1).max(200),documento:z.string().max(100).optional(),
 contacto:z.string().max(300).optional(),notas:z.string().max(2000).optional(),
}),async(data,client)=>operationMessage(await runOperation(client,'counterparty.save',data)),
{name:'counterparty.save',revalidate:['/gestion','/movimientos','/finanzas']});

export const reverseFunding=crearAccion(z.object({id:textSchema,fecha:daySchema,motivo:textSchema}),async(data,client)=>
 operationMessage(await runOperation(client,'company.reverse',{...data,fecha:fechaOperacionMs(data.fecha)})),
 {name:'company.reverse',roles:['admin'],revalidate:['/','/finanzas','/finanzas/empresa','/finanzas/analisis','/costos']});

const assetSchema=z.object({
 nombre:textSchema,valor_origen:amountSchema,valor_residual:z.string().regex(/^\d{1,12}(\.\d{1,2})?$/),
 vida_util_meses:z.coerce.number().int().min(1).max(1200),primer_mes:z.string().regex(/^\d{4}-(0[1-9]|1[0-2])$/),
 notas:z.string().trim().min(1).max(2000),
}).refine(data=>Number(data.valor_residual)<=Number(data.valor_origen),{path:['valor_residual'],message:'El residual debe ser menor o igual al valor de origen.'});
export const openAsset=crearAccion(assetSchema,async(data,client)=>operationMessage(await runOperation(client,'company.asset-open',data)),
{name:'company.asset-open',roles:['admin'],revalidate:['/','/finanzas/empresa','/costos','/finanzas/analisis']});
