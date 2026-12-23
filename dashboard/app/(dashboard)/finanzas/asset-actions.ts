'use server';
import {z} from 'zod';
import {crearAccion,fechaOperacionMs,fechaVencimientoMs} from '@/lib/db/actions';
import {assetPurchaseSchema,assetRevalueSchema,assetDisposalSchema} from '@/lib/finance/asset-lifecycle';
import {runOperation} from '@/lib/commands/rpc';
import {operationMessage} from '@/lib/commands/message';
import {daySchema,textSchema} from '@/lib/commands/finance-input';
const routes=['/','/finanzas','/finanzas/empresa','/finanzas/analisis','/finanzas/presupuesto','/costos'];
export const purchaseAsset=crearAccion(assetPurchaseSchema,async(data,client)=>operationMessage(await runOperation(client,'company.asset-purchase',{
 ...data,fecha:fechaOperacionMs(data.fecha),vencimiento:fechaVencimientoMs(data.vencimiento),
})),{name:'company.asset-purchase',roles:['admin'],revalidate:routes});
export const revalueAsset=crearAccion(assetRevalueSchema,async(data,client)=>operationMessage(await runOperation(client,'company.asset-revalue',data)),
 {name:'company.asset-revalue',roles:['admin'],revalidate:routes});
export const disposeAsset=crearAccion(assetDisposalSchema,async(data,client)=>operationMessage(await runOperation(client,'company.asset-dispose',{
 ...data,fecha:fechaOperacionMs(data.fecha),vencimiento:fechaVencimientoMs(data.vencimiento),
})),{name:'company.asset-dispose',roles:['admin'],revalidate:routes});
export const reverseAsset=crearAccion(z.object({id:textSchema,expected_version:z.coerce.number().int().positive(),fecha:daySchema,motivo:textSchema.max(2000)}),
 async(data,client)=>operationMessage(await runOperation(client,'company.asset-reverse',{...data,fecha:fechaOperacionMs(data.fecha)})),
 {name:'company.asset-reverse',roles:['admin'],revalidate:routes});

export const cancelAsset=crearAccion(z.object({id:textSchema,expected_version:z.coerce.number().int().positive(),fecha:daySchema,motivo:textSchema.max(2000)}),
 async(data,client)=>operationMessage(await runOperation(client,'company.asset-cancel',{...data,fecha:fechaOperacionMs(data.fecha)})),
 {name:'company.asset-cancel',roles:['admin'],revalidate:routes});
