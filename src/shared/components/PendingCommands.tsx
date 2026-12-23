import React from 'react';
import {View,Text} from 'react-native';
import {useCommandQueue} from '@store/commandQueueStore';
import {colors} from '@theme/index';
export function PendingCommands(){
 const commands=useCommandQueue(state=>state.commands);
 const pending=commands.filter(command=>command.status==='pending').length;
 const review=commands.filter(command=>command.status==='review');
 return <View style={{padding:12,gap:8}}>
  <Text style={{color:colors.textPrimary}}>{pending} operaciones pendientes de confirmar</Text>
  {review.map(command=><Text key={command.key} style={{color:colors.warning}}>{command.name} · {command.message}</Text>)}
 </View>;
}
