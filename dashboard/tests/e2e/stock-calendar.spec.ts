import {test,expect} from '@playwright/test';
import {randomUUID} from 'node:crypto';
import {browserDatabase} from './database';
const {pool,command}=browserDatabase();
test.afterAll(()=>pool.end());
test.describe.configure({mode:'serial'});
import {businessToday} from '../../lib/calc/business-date';
async function login(page:import('@playwright/test').Page){await page.goto('/login');await page.getByLabel('Email',{exact:true}).fill('admin@test.invalid');await page.getByLabel('Contraseña',{exact:true}).fill('local-test-only');await page.getByRole('button',{name:'Ingresar',exact:true}).click();await expect(page.getByRole('heading',{name:'Caja y compromisos'})).toBeVisible();}
test('generic intake, electronic linking and TanStack controls work together',async({page})=>{
 const lot=await command('stock.lot-save',{nombre:'Lecturas '+randomUUID().slice(0,8)});
 await login(page);await page.goto('/stock');const before=Number((await page.getByText(/^\d+ animales$/).innerText()).split(' ')[0]);await page.getByRole('button',{name:'Nuevo animal',exact:true}).click();await page.getByLabel('Tipo de alta',{exact:true}).selectOption('GENERICO');await page.getByLabel('Cantidad de animales',{exact:true}).fill('2');await page.getByRole('dialog').getByLabel('Lote',{exact:true}).selectOption(String(lot.id));await page.getByRole('button',{name:'Guardar',exact:true}).click();await expect(page.getByText(`${before+2} animales`,{exact:true})).toBeVisible();
 await page.getByRole('button',{name:'Animal',exact:true}).click();await expect(page.getByRole('columnheader',{name:'Animal'})).toHaveAttribute('aria-sort','descending');await page.getByLabel('Filas por página').selectOption('10');
 const target=(await pool.query('SELECT id FROM animals WHERE lote_id=$1 ORDER BY id LIMIT 1',[lot.id])).rows[0].id;
 await page.goto('/stock/manga');await page.getByLabel('Lectura RFID',{exact:true}).fill('982999000000001');await page.getByLabel('Lectura RFID',{exact:true}).press('Enter');await page.getByLabel('Destino lectura 1').selectOption(target);await page.getByLabel('Caravana visual lectura 1').fill('MANGA-1');
 await page.getByLabel('Lectura RFID',{exact:true}).fill('982999000000001');await page.getByLabel('Lectura RFID',{exact:true}).press('Enter');await expect(page.getByText('1 lecturas en revisión')).toBeVisible();await page.getByRole('button',{name:'Confirmar 1 lecturas'}).click();await expect(page.getByText('0 lecturas en revisión')).toBeVisible();
 await page.goto('/stock');await expect(page.getByText(`${before+2} animales`,{exact:true})).toBeVisible();await expect(page.getByRole('link',{name:'MANGA-1',exact:true})).toBeVisible();await expect(page.getByText('982999000000001',{exact:true})).toBeVisible();
});
test('per-head sales select animals by lot and expose the saved quotation',async({page})=>{
 await login(page);await page.goto('/movimientos');await page.getByRole('button',{name:'Registrar movimiento',exact:true}).click();await page.getByLabel('Buscar animales para movimiento').fill('MANGA-1');await page.getByLabel('Seleccionar todos los animales filtrados (1)',{exact:true}).check();await page.getByLabel('Forma de cotización',{exact:true}).selectOption('CABEZA');await page.getByLabel('Precio por cabeza (ARS)',{exact:true}).fill('1500');await expect(page.getByText(/1 cabezas · total calculado/)).toBeVisible();await page.getByRole('button',{name:'Guardar',exact:true}).click();await expect(page.getByRole('heading',{name:'Registrar movimiento de ganado',exact:true})).toHaveCount(0);await expect(page.getByText(/por cabeza/).last()).toBeVisible();
});
test('calendar dates, views, cancellation and real application work',async({page})=>{
 await login(page);await page.goto('/sanidad');await page.getByRole('button',{name:'Producto',exact:true}).click();await page.getByLabel('Nombre',{exact:true}).fill('Vacuna navegador');await page.getByLabel('Días de retiro',{exact:true}).fill('3');await page.getByRole('button',{name:'Guardar',exact:true}).click();
 for(let n=0;n<2;n++){await page.getByRole('button',{name:'Programar',exact:true}).click();await page.getByRole('dialog').getByLabel('Producto',{exact:true}).selectOption({label:'Vacuna navegador · retiro 3 días'});await page.getByRole('dialog').getByLabel('Fecha',{exact:true}).fill(businessToday());await page.getByRole('button',{name:'Guardar',exact:true}).click();await expect(page.getByRole('heading',{name:'Programar en el calendario'})).toHaveCount(0);}
 await page.getByRole('button',{name:'Semana',exact:true}).click();await expect(page.getByRole('button',{name:'Semana',exact:true})).toHaveAttribute('aria-pressed','true');await page.getByRole('button',{name:'Día',exact:true}).click();await page.getByRole('button',{name:'Cancelar programación',exact:true}).first().click();await expect(page.getByText('Todo el rodeo · cancelado')).toBeVisible();
 await page.getByRole('button',{name:'Aplicar',exact:true}).click();await page.getByRole('button',{name:'Guardar',exact:true}).click();await expect(page.getByRole('heading',{name:'Aplicar tarea programada'})).toHaveCount(0);await expect(page.getByText('Todo el rodeo · completado')).toBeVisible();
});
