import React from 'react';
import {Text} from 'react-native';
import {fireEvent,render,screen,waitFor} from '@testing-library/react-native';
import {SafeAreaProvider} from 'react-native-safe-area-context';
import {RootNavigator} from '../RootNavigator';

function mockScreen(label:string){return <Text>{label}</Text>;}
jest.mock('@features/scan/ScanScreen',()=>({ScanScreen:()=>mockScreen('Pantalla Manga')}));
jest.mock('@features/inventory/InventoryScreen',()=>({InventoryScreen:()=>mockScreen('Pantalla Inventario')}));
jest.mock('@features/sanidad/SanidadScreen',()=>({SanidadScreen:()=>mockScreen('Pantalla Sanidad')}));
jest.mock('@features/potreros/PotrerosScreen',()=>({PotrerosScreen:()=>mockScreen('Pantalla Potreros')}));
jest.mock('@features/dashboard/DashboardScreen',()=>({DashboardScreen:()=>mockScreen('Pantalla Empresa')}));
jest.mock('@features/financiero/FinancieroScreen',()=>({FinancieroScreen:()=>mockScreen('Pantalla Finanzas')}));
jest.mock('@features/settings/SettingsScreen',()=>({SettingsScreen:()=>mockScreen('Pantalla Ajustes')}));

it('opens the real navigator and switches through all seven configured field modules',async()=>{
 render(<SafeAreaProvider initialMetrics={{frame:{x:0,y:0,width:390,height:844},insets:{top:0,bottom:34,left:0,right:0}}}><RootNavigator/></SafeAreaProvider>);
 await waitFor(()=>expect(screen.getByText('Pantalla Manga')).toBeTruthy());
 for(const [tab,title]of [['Inventario','Inventario'],['Sanidad','Sanidad'],['Potreros','Potreros'],['Dashboard','Empresa'],['Finanzas','Finanzas'],['Ajustes','Ajustes'],['Escanear','Manga']]){
  fireEvent.press(screen.getByText(tab));
  await waitFor(()=>expect(screen.getByText('Pantalla '+title)).toBeTruthy());
 }
});
