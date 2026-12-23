import {normalizeChanges} from '../normalizeChanges';
it('sends absent optional relationships as NULL without rewriting a required identifier',()=>{
 const changes={animals:{created:[{id:'a',id_caravana:'',lote_id:'',potrero_id:''}],updated:[],deleted:[]}};
 expect(normalizeChanges(changes).animals.created[0]).toEqual({id:'a',id_caravana:'',lote_id:null,potrero_id:null});
 expect(changes.animals.created[0].lote_id).toBe('');
});
it('normalizes a legacy pending task while retaining terminal states and stable IDs',()=>{
 const changes={scheduled_operations:{created:[{id:'one',lote_id:'',estado:'PENDING'},{id:'two',lote_id:null,estado:'CANCELADO'}],updated:[],deleted:[]}};
 expect(normalizeChanges(changes).scheduled_operations.created).toEqual([{id:'one',lote_id:null,estado:'PENDIENTE'},{id:'two',lote_id:null,estado:'CANCELADO'}]);
});
