import {test,expect,type Page} from '@playwright/test';
import {randomUUID} from 'node:crypto';
import {ADMIN,browserDatabase} from './database';
const {pool,command}=browserDatabase();
test.afterAll(()=>pool.end());
async function login(page:Page,user='admin'){
 await page.goto('/login');await page.getByLabel('Email',{exact:true}).fill(user+'@test.invalid');
 await page.getByLabel('Contraseña',{exact:true}).fill('local-test-only');
 await page.getByRole('button',{name:'Ingresar',exact:true}).click();
 await expect(page.getByRole('heading',{name:user==='advisor'?'Acceso pendiente de aprobación':'Caja y compromisos',exact:true})).toBeVisible();
}
test('dialog contains keyboard focus and retains a draft after validation and Escape',async({page})=>{
 await login(page);await page.goto('/stock');
 const trigger=page.getByRole('button',{name:'Nuevo lote',exact:true});await trigger.click();
 const dialog=page.getByRole('dialog',{name:'Nuevo lote',exact:true});
 expect(await dialog.evaluate(element=>element.contains(document.activeElement))).toBe(true);
 await dialog.getByLabel('Nombre',{exact:true}).fill(' ');
 await dialog.getByLabel('Descripción del grupo (opcional)').fill('Borrador conservado');
 await dialog.getByRole('button',{name:'Guardar',exact:true}).click();
 await expect(dialog.getByRole('alert')).toBeVisible();
 await expect(dialog.getByLabel('Descripción del grupo (opcional)')).toHaveValue('Borrador conservado');
 await dialog.getByRole('button',{name:'Guardar',exact:true}).focus();await page.keyboard.press('Tab');
 expect(await dialog.evaluate(element=>element.contains(document.activeElement))).toBe(true);
 await page.keyboard.press('Escape');await expect(trigger).toBeFocused();await trigger.click();
 await expect(dialog.getByLabel('Descripción del grupo (opcional)')).toHaveValue('Borrador conservado');
 await dialog.getByLabel('Nombre',{exact:true}).fill('Lote teclado '+randomUUID().slice(0,8));
 await dialog.getByRole('button',{name:'Guardar',exact:true}).click();await expect(dialog).toHaveCount(0);
});
test('a mixed selection survives category filters and confirms all five animals',async({page})=>{
 const lot=await command('stock.lot-save',{nombre:'Mixto '+randomUUID().slice(0,8)});
 for(const [categoria,cantidad]of [['Vaca',3],['Vaquillona',2]] as const)await command('stock.generic',{cantidad,sexo:'H',categoria,lote_id:lot.id,fecha:Date.now()-1000});
 await login(page);await page.goto('/movimientos');await page.getByRole('button',{name:'Registrar movimiento',exact:true}).click();
 const dialog=page.getByRole('dialog');await dialog.getByLabel('Filtrar animales por lote').selectOption(String(lot.id));
 for(const [category,count]of [['Vaca',3],['Vaquillona',2]] as const){
  await dialog.getByLabel('Categoría de animales').selectOption(category);
  await dialog.getByLabel(`Seleccionar todos los animales filtrados (${count})`,{exact:true}).check();
 }
 await expect(dialog.getByText(/^5 animales seleccionados/)).toBeVisible();
 await expect(dialog.locator('input[name="animal_ids"]')).toHaveValue(/^\[.+\]$/);
 await dialog.getByLabel('Forma de cotización').selectOption('CABEZA');
 await dialog.getByLabel('Precio por cabeza (ARS)',{exact:true}).fill('1000');
 await dialog.getByRole('button',{name:'Guardar',exact:true}).click();await expect(dialog).toHaveCount(0);
 expect(Number((await pool.query('SELECT count(*) FROM animals WHERE lote_id=$1 AND estado=\'VENDIDO\'',[lot.id])).rows[0].count)).toBe(5);
});
test('a customer is linked to a document and a saved analysis retains its original cut',async({page})=>{
 const name='Cliente '+randomUUID().slice(0,8);
 await login(page);await page.goto('/gestion?vista=terceros');await page.getByRole('button',{name:'Crear cliente / proveedor',exact:true}).click();
 let dialog=page.getByRole('dialog');await dialog.getByLabel('Nombre',{exact:true}).fill(name);
 await dialog.getByRole('button',{name:'Guardar',exact:true}).click();await expect(dialog).toHaveCount(0);
 await page.goto('/finanzas');await page.getByRole('button',{name:'Registrar operación',exact:true}).click();
 await page.getByRole('button',{name:'Gasto / ingreso',exact:true}).click();dialog=page.getByRole('dialog');
 await dialog.getByLabel('Monto total (ARS)',{exact:true}).fill('12.50');await dialog.getByLabel('Cliente / proveedor',{exact:true}).fill(name);
 await dialog.getByRole('button',{name:'Guardar',exact:true}).click();await expect(dialog).toHaveCount(0);
 expect((await pool.query('SELECT tercero_id FROM movimientos_financieros WHERE contraparte=$1',[name])).rows[0].tercero_id).toBeTruthy();
 await page.goto('/analisis');await page.getByRole('button',{name:'Nueva pregunta / análisis',exact:true}).click();dialog=page.getByRole('dialog');
 await dialog.getByLabel('Título',{exact:true}).fill(name);await dialog.getByLabel('Pregunta',{exact:true}).fill('¿Qué obligaciones existen en este corte?');
 await dialog.getByLabel('Método y límites',{exact:true}).fill('Revisar los documentos, sin proyectar cobros.');
 await dialog.getByRole('button',{name:'Guardar',exact:true}).click();await expect(dialog).toHaveCount(0);
 const section=page.locator('[id^="analisis-"]').filter({hasText:name});const link=section.getByRole('link',{name:'Exportar corte, datos y fuentes'});
 const href=(await link.getAttribute('href'))!;const before=await (await page.request.get(href)).json();
 await command('finance.document',{tipo:'GASTO',categoria:'OTRO',monto:'999',fecha:Date.now()-1000,vencimiento:Date.now()-1000,contraparte:'Posterior'});
 expect(await (await page.request.get(href)).json()).toEqual(before);
});
test('device authorization can be revoked and a pending advisor cannot read the establishment',async({page})=>{
 await login(page);await page.goto('/config');await page.getByLabel('Operador',{exact:true}).selectOption(ADMIN);
 const name='Teléfono '+randomUUID().slice(0,8);await page.getByLabel('Nombre del teléfono',{exact:true}).fill(name);
 await page.getByRole('button',{name:'Autorizar teléfono',exact:true}).click();
 const status=page.getByRole('status').filter({hasText:'Copiá esta URL'});await expect(status).toBeVisible();
 const path=(await status.innerText()).match(/\/api\/k\/[a-f0-9]{64}/)?.[0];expect(path).toBeTruthy();
 expect((await page.request.get(path+'/sync/ping')).status()).toBe(200);
 const device=(await pool.query('SELECT id FROM dispositivos_campo WHERE nombre=$1',[name])).rows[0].id;
 const body={name:'finance.document',key:randomUUID(),device_id:device,data:{tipo:'GASTO',categoria:'OTRO',monto:'12.50',contraparte:name,fecha:Date.now()-1000}};
 const first=await page.request.post(path+'/sync/command',{data:body});expect(first.status()).toBe(200);
 expect(await (await page.request.post(path+'/sync/command',{data:body})).json()).toEqual(await first.json());
 expect((await page.request.post(path+'/sync/command',{data:'x'.repeat(4000001)})).status()).toBe(413);
 await page.getByText(name+' · Autorizado',{exact:true}).locator('..').getByRole('button',{name:'Revocar',exact:true}).click();
 await page.getByRole('dialog').getByRole('button',{name:'Guardar',exact:true}).click();
 await expect(page.getByRole('dialog')).toHaveCount(0);expect((await page.request.get(path+'/sync/ping')).status()).toBe(401);
 await pool.query("UPDATE perfiles SET aprobado=false WHERE email='advisor@test.invalid'");
 try{await page.context().clearCookies();await login(page,'advisor');await page.goto('/stock');await expect(page.getByRole('heading',{name:'Acceso pendiente de aprobación',exact:true})).toBeVisible();}
 finally{await pool.query("UPDATE perfiles SET aprobado=true WHERE email='advisor@test.invalid'");}
});
test('all primary pages fit at 360 and 390 pixels with enlarged text',async({page})=>{
 await login(page);
 for(const width of [360,390]){
  await page.setViewportSize({width,height:844});
  for(const route of ['/','/stock','/movimientos','/sanidad','/reproduccion','/nutricion','/costos','/finanzas','/finanzas/analisis','/finanzas/empresa','/analisis','/buscar','/config','/gestion?vista=planes']){
   const response=await page.goto(route);expect(response?.status(),route).toBe(200);
   await page.evaluate(()=>{document.documentElement.style.fontSize='20px';});
   await expect(page.getByRole('heading',{level:1})).toBeVisible();
   await expect.poll(()=>page.evaluate(()=>document.documentElement.scrollWidth<=window.innerWidth),{message:`${width}px ${route}`}).toBe(true);
  }
 }
});
test('company records principal and interest together, reverses them, and opens an asset without cash',async({page})=>{
 const account=await command('finance.account',{nombre:'Banco empresa '+randomUUID().slice(0,8),saldo_inicial:'0',fecha:Date.now()-1000});
 const creditor='Acreedor '+randomUUID().slice(0,8);
 await login(page);await page.goto('/finanzas/empresa');
 const open=page.getByRole('button',{name:'Registrar aporte, retiro o préstamo',exact:true});
 await open.click();let dialog=page.getByRole('dialog');
 await dialog.getByLabel('Operación',{exact:true}).selectOption('PRESTAMO');await dialog.getByLabel('Cuenta',{exact:true}).selectOption(String(account.id));
 await dialog.getByLabel('Importe de capital (ARS)',{exact:true}).fill('200000');await dialog.getByLabel('Motivo',{exact:true}).fill('Capital de trabajo');
 await dialog.getByLabel('Acreedor',{exact:true}).fill(creditor);
 await dialog.getByLabel('Vencimiento del préstamo',{exact:true}).fill('2027-12-31');
 await dialog.getByRole('button',{name:'Guardar',exact:true}).click();await expect(dialog).toHaveCount(0);
 const loan=(await pool.query('SELECT id FROM financiamientos WHERE acreedor=$1',[creditor])).rows[0].id;
 await open.click();dialog=page.getByRole('dialog');await dialog.getByLabel('Operación',{exact:true}).selectOption('CAPITAL');
 await dialog.getByLabel('Cuenta',{exact:true}).selectOption(String(account.id));await dialog.getByLabel('Préstamo',{exact:true}).selectOption(loan);
 await dialog.getByLabel('Importe de capital (ARS)',{exact:true}).fill('100000');await dialog.getByLabel('Intereses pagados (ARS)',{exact:true}).fill('5000');
 await dialog.getByLabel('Motivo',{exact:true}).fill('Cuota');await dialog.getByRole('button',{name:'Guardar',exact:true}).click();await expect(dialog).toHaveCount(0);
 expect(Number((await pool.query('SELECT saldo FROM financiamientos WHERE id=$1',[loan])).rows[0].saldo)).toBe(100000);
 await page.getByText(/^CAPITAL ·/).locator('..').getByRole('button',{name:'Revertir',exact:true}).click();dialog=page.getByRole('dialog');
 await dialog.getByLabel('Motivo de corrección',{exact:true}).fill('Cuota registrada en la cuenta equivocada');
 await dialog.getByRole('button',{name:'Guardar',exact:true}).click();await expect(dialog).toHaveCount(0);
 expect(Number((await pool.query('SELECT saldo FROM financiamientos WHERE id=$1',[loan])).rows[0].saldo)).toBe(200000);
 await page.getByRole('button',{name:'Registrar activo existente',exact:true}).click();dialog=page.getByRole('dialog');
 await dialog.getByLabel('Activo',{exact:true}).fill('Balanza de apertura '+randomUUID().slice(0,8));
 await dialog.getByLabel('Valor de apertura (ARS)',{exact:true}).fill('1000');await dialog.getByLabel('Vida útil restante (meses)',{exact:true}).fill('3');
 await dialog.getByLabel('Respaldo y criterio de valuación',{exact:true}).fill('Inventario inicial confirmado');
 await dialog.getByRole('button',{name:'Guardar',exact:true}).click();await expect(dialog).toHaveCount(0);
 expect(Number((await pool.query('SELECT sum(monto) total FROM asientos_caja WHERE cuenta_id=$1',[account.id])).rows[0].total)).toBe(200000);
});
