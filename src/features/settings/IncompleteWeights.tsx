import React,{useEffect,useState} from 'react';
import {View,Text,Alert} from 'react-native';
import {Q} from '@nozbe/watermelondb';
import {useDatabase} from '@shared/hooks/useDatabase';
import {EventoRepository} from '@data/repositories/EventoRepository';
import type EventoModel from '@data/models/EventoModel';
import {Button} from '@shared/components/Button';
import {colors} from '@theme/index';
export function IncompleteWeights(){
 const database=useDatabase();
 const [events,setEvents]=useState<EventoModel[]>([]);
 useEffect(()=>{
  const subscription=database.get<EventoModel>('eventos')
   .query(Q.where('tipo','PESAJE'),Q.where('_status','created')).observe()
   .subscribe({next:rows=>setEvents(rows.filter(row=>row.valor==null||row.valor<=0||!Number.isFinite(row.valor))),error:()=>Alert.alert('Capturas','No se pudieron revisar las pesadas antiguas.')});
  return ()=>subscription.unsubscribe();
 },[database]);
 const review=(event:EventoModel)=>Alert.alert('Conservar captura sin peso',
  'La captura quedará como observación con su fecha e identidad. Registrá una nueva pesada cuando dispongas de la medición.',
  [{text:'Volver',style:'cancel'},{text:'Conservar observación',onPress:()=>{
   void new EventoRepository(database).keepIncompleteAsObservation(event.id).catch(()=>Alert.alert('Captura','No se pudo conservar la revisión.'));
  }}]);
 return <View style={{gap:8}}>
  {events.length>0&&<Text style={{color:colors.warning}}>{events.length} capturas antiguas sin peso válido requieren revisión antes de confirmar el envío.</Text>}
  {events.map(event=><View key={event.id}>
   <Text style={{color:colors.textPrimary}}>{new Date(event.timestamp).toLocaleString('es-AR')} · {event.animalId}</Text>
   <Button label="Revisar captura incompleta" onPress={()=>review(event)}/>
  </View>)}
 </View>;
}
