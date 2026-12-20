import {nativeUserMessage} from '@shared/utils/nativeUserMessage';
import React,{useEffect,useState} from 'react';
import {View,Text,TextInput,TouchableOpacity,Alert} from 'react-native';
import {useDatabase} from '@shared/hooks/useDatabase';
import {useServerState} from '@store/serverStateStore';
import {useCommandQueue} from '@store/commandQueueStore';
import {Button} from '@shared/components/Button';
import {SanidadRepository} from '@data/repositories/SanidadRepository';
import type {OperationCatalogModel} from '@data/models/OperationCatalogModel';
import {parseDecimal} from '@shared/utils/numericInput';
import {colors} from '@theme/index';
export function BatchTreatment({ids,onCaptured}:{ids:string[];onCaptured:()=>void}){
 const database=useDatabase();
 const snapshot=useServerState();
 const [operations,setOperations]=useState<OperationCatalogModel[]>([]);
 const [operationId,setOperationId]=useState('');
 const [batchId,setBatchId]=useState('');
 const [dose,setDose]=useState('');
 const [saving,setSaving]=useState(false);
 useEffect(()=>{
  const subscription=new SanidadRepository(database).queryOperations().observe().subscribe({
   next:setOperations,error:()=>Alert.alert('Catálogo','No se pudo cargar el catálogo sanitario.'),
  });
  return ()=>subscription.unsubscribe();
 },[database]);
 const supply=snapshot.healthSupplies.find(row=>row.operationId===operationId);
 const batches=snapshot.batches.filter(row=>row.supplyId===supply?.id);
 const valid=operationId&&parseDecimal(dose)!=null&&(parseDecimal(dose)??0)>0&&(!supply||batchId)&&ids.length>0;
 const capture=async()=>{
  if(!valid)return;
  setSaving(true);
  try{
   await useCommandQueue.getState().enqueue('health.apply-many',{
    animal_ids:ids,operation_id:operationId,dosis:parseDecimal(dose)!,fecha:Date.now(),
    insumo_id:supply?.id??null,partida_id:batchId||null,
   });
   onCaptured();
  }catch (error) {
      Alert.alert('Aplicación pendiente', nativeUserMessage(error, 'BatchTreatment.save', 'No se pudo conservar la captura. Revisá la autorización y volvé a intentar.'));}
  finally{setSaving(false);}
 };
 return <View style={{gap:12}}>
  <Text style={{color:colors.textPrimary}}>Producto aplicado a {ids.length} animales</Text>
  {operations.map(operation=><TouchableOpacity key={operation.id} onPress={()=>{setOperationId(operation.id);setBatchId('');}}>
   <Text style={{color:operation.id===operationId?colors.primary:colors.textPrimary,padding:8}}>{operation.nombre}</Text>
  </TouchableOpacity>)}
  {batches.map(batch=><TouchableOpacity key={batch.id} onPress={()=>setBatchId(batch.id)}>
   <Text style={{color:batch.id===batchId?colors.primary:colors.textPrimary}}>{batch.name} · {batch.quantity} {supply?.unit}</Text>
  </TouchableOpacity>)}
  <Text style={{color:colors.textPrimary}}>Dosis por animal {supply?.unit??'(unidad del producto)'}</Text>
  <TextInput accessibilityLabel="Dosis por animal" keyboardType="decimal-pad" value={dose} onChangeText={setDose} style={{color:colors.textPrimary,padding:12,borderWidth:1,borderColor:colors.border}}/>
  <Text style={{color:colors.textSecondary}}>Se conserva la solicitud y se confirma producto, partida, existencias y destinatarios al conectar.</Text>
  <Button label="Conservar aplicación" disabled={!valid||saving} loading={saving} onPress={capture}/>
 </View>;
}
