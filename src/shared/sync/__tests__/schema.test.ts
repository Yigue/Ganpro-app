import {syncResponseSchema} from '../schema';
it('accepts additive delivery snapshots while retaining strict IDs and finite values',()=>{
 const response={timestamp:1000,changes:{potrero_feeding_logs:{created:[{id:'delivery',cantidad_kg:100,snapshot_formula:[{suplemento_id:'food',porcentaje:100}]}],updated:[],deleted:[]}}};
 expect(syncResponseSchema.parse(response).changes.potrero_feeding_logs.created).toHaveLength(1);
 expect(syncResponseSchema.safeParse({...response,timestamp:Infinity}).success).toBe(false);
 expect(syncResponseSchema.safeParse({timestamp:1000,changes:{animals:{created:[{id:{bad:true}}],updated:[],deleted:[]}}}).success).toBe(false);
});
