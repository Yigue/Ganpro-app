import type {SyncDatabaseChangeSet,SyncTableChangeSet} from '@nozbe/watermelondb/sync';
const optionalReferences:Record<string,string[]>={
 animals:['lote_id','potrero_id'],operation_logs:['animal_id','lote_id'],
 scheduled_operations:['lote_id'],eventos:['lote_destino_id'],
 animal_movements:['lote_origen_id','lote_destino_id','potrero_origen_id','potrero_destino_id'],
 movimientos_financieros:['lote_id','animal_id'],
};
/** Older v3 forms used empty strings for absent optional relationships; PostgreSQL expects NULL. */
export function normalizeChanges(changes:SyncDatabaseChangeSet):SyncDatabaseChangeSet{
 const entries=Object.entries<SyncTableChangeSet>(changes);
 return Object.fromEntries(entries.map(([table,group])=>{
  const rows=(records:typeof group.created)=>records.map(record=>{
   const row={...record};
   for(const field of optionalReferences[table]??[])if(row[field]==='')row[field]=null;
   if(table==='scheduled_operations'&&row.estado==='PENDING')row.estado='PENDIENTE';
   return row;
  });
  return [table,{...group,created:rows(group.created),updated:rows(group.updated)}];
 }));
}
