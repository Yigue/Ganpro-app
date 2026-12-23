import {displayAnimalIdentity} from '@shared/utils/animalIdentity';
import React, {useEffect, useState} from 'react';
import {Modal, ScrollView, Text, Button} from 'react-native';
import {Q} from '@nozbe/watermelondb';
import {useDatabase} from '@shared/hooks/useDatabase';
import type AnimalModel from '@data/models/AnimalModel';
import type EventoModel from '@data/models/EventoModel';
import {useServerState} from '@store/serverStateStore';
import {colors} from '@theme/index';

export function AnimalDetail({id,onClose}:{id:string;onClose:()=>void}) {
  const database = useDatabase();
  const [animal,setAnimal] = useState<AnimalModel | null>(null);
  const [events,setEvents] = useState<EventoModel[]>([]);
  const [failed,setFailed] = useState(false);
  const until = useServerState(state=>state.withdrawals.find(row=>row.animalId===id)?.until);
  const asOf = useServerState(state=>state.asOf);
  useEffect(()=>{
    const fail = () => setFailed(true);
    const records = database.get<AnimalModel>('animals').query(Q.where('id',id)).observe().subscribe({next:rows=>setAnimal(rows[0]??null),error:fail});
    const history = database.get<EventoModel>('eventos').query(Q.where('animal_id',id),Q.sortBy('timestamp',Q.desc)).observe().subscribe({next:setEvents,error:fail});
    return ()=>{records.unsubscribe();history.unsubscribe();};
  },[database,id]);
  return <Modal visible animationType="slide" onRequestClose={onClose}>
    <ScrollView contentContainerStyle={{padding:24, gap:16, backgroundColor:colors.background, flexGrow:1}}>
      <Button title="Cerrar ficha" onPress={onClose}/>
      <Text style={{color:colors.textPrimary,fontSize:24}}>{animal?displayAnimalIdentity(animal):'Ficha del animal'}</Text>
      {failed&&<Text style={{color:colors.error}}>No se pudo cargar la ficha. Cerrá y volvé a abrir.</Text>}
      <Text style={{color:colors.textPrimary}}>{animal?.categoria} · {animal?.estado}</Text>
      <Text style={{color:colors.textPrimary}}>RFID: {animal?.rfid ?? 'Sin lectura electrónica'}</Text>
      <Text style={{color:colors.textPrimary}}>Peso de ficha (puede ser estimado): {animal?.pesoActual ?? 'Sin dato'} kg</Text>
      <Text style={{color:colors.textPrimary}}>Retiro confirmado: {until&&until>Date.now()?new Date(until).toLocaleDateString('es-AR'):'Consultar última confirmación'}</Text>
      <Text style={{color:colors.textPrimary}}>Último corte del servidor: {asOf?new Date(asOf).toLocaleString('es-AR'):'Pendiente de conexión'}</Text>
      <Text style={{color:colors.textPrimary}}>Historial local</Text>
      {events.map(event=><Text key={event.id} style={{color:colors.textPrimary}}>
        {new Date(event.timestamp).toLocaleDateString('es-AR')} · {event.tipo.replaceAll('_',' ').toLocaleLowerCase('es-AR')} {event.valor??''} · {event.notas}
      </Text>)}
    </ScrollView>
  </Modal>;
}
