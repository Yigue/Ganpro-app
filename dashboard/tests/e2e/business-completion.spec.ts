import {test,expect,type Page} from '@playwright/test';
import {randomUUID} from 'node:crypto';
import {browserDatabase,ADMIN} from './database';
const {pool,command,entry}=browserDatabase();
test.afterAll(()=>pool.end());
async function login(page:Page){
 await page.goto('/login');await page.getByLabel('Email',{exact:true}).fill('admin@test.invalid');
 await page.getByLabel('Contraseña',{exact:true}).fill('local-test-only');await page.getByRole('button',{name:'Ingresar',exact:true}).click();
 await expect(page.getByRole('heading',{name:'Caja y compromisos',exact:true})).toBeVisible();
}
test('liquidates a sale as a cost without creating a cash posting and reverses the deduction',async({page})=>{
 const tag='LIQ-'+randomUUID().slice(0,8),date=Date.now()-2000;
 await entry([tag],{fecha:date});const sale=await command('stock.movement',{tipo:'VENTA',caravanas:[tag],kg:300,monto:'1000',fecha:date+1,contraparte:'Liquidación '+tag});
 await login(page);await page.goto('/finanzas');await page.getByRole('button',{name:'Liquidar venta',exact:true}).click();
 let dialog=page.getByRole('dialog');await dialog.getByLabel('Venta pendiente',{exact:true}).selectOption(String(sale.id));
 await dialog.getByLabel('Descripción',{exact:true}).fill(tag);await dialog.getByLabel('Liquidación / certificado de respaldo',{exact:true}).fill('LIQ-'+tag);
 await dialog.getByLabel('Importe a descontar (ARS)',{exact:true}).fill('100');await dialog.getByLabel('Motivo / autorización',{exact:true}).fill('Liquidación recibida');
 await dialog.getByRole('button',{name:'Guardar',exact:true}).click();await expect(dialog).toHaveCount(0);
 const row=(await pool.query('SELECT * FROM compensaciones_documentos WHERE ingreso_id=$1',[sale.id])).rows[0];expect(row.monto).toBe('100.00');
 expect((await pool.query('SELECT count(*)::int n FROM asientos_caja WHERE movimiento_id=$1',[sale.id])).rows[0].n).toBe(0);
 await page.locator('p.font-medium').filter({hasText:tag}).locator('..').getByRole('button',{name:'Revertir deducción',exact:true}).click();dialog=page.getByRole('dialog');
 await dialog.getByLabel('Motivo / autorización',{exact:true}).fill('Liquidación corregida');await dialog.getByRole('button',{name:'Guardar',exact:true}).click();await expect(dialog).toHaveCount(0);
 expect((await pool.query('SELECT anulado_en FROM compensaciones_documentos WHERE id=$1',[row.id])).rows[0].anulado_en).not.toBeNull();
});
test('creates and revises a monthly budget and preserves the prior plan',async({page})=>{
 const name='Plan '+randomUUID().slice(0,8);
 await login(page);await page.goto('/finanzas/presupuesto');await page.getByRole('button',{name:'Crear presupuesto',exact:true}).click();
 let dialog=page.getByRole('dialog');await dialog.getByLabel('Nombre del presupuesto',{exact:true}).fill(name);
 await dialog.getByLabel('Criterios y supuestos',{exact:true}).fill('Costos previstos del mes');await dialog.getByLabel('Importe (ARS)',{exact:true}).fill('1200');
 await dialog.getByRole('button',{name:'Guardar',exact:true}).click();await expect(dialog).toHaveCount(0);
 const first=(await pool.query('SELECT * FROM presupuestos_empresa WHERE titulo=$1',[name])).rows[0];
 await page.locator('#presupuesto-'+first.id).getByRole('button',{name:'Revisar presupuesto',exact:true}).click();dialog=page.getByRole('dialog');
 await dialog.getByLabel('Importe (ARS)',{exact:true}).fill('1500');await dialog.getByRole('button',{name:'Guardar',exact:true}).click();await expect(dialog).toHaveCount(0);
 expect((await pool.query('SELECT lineas FROM presupuestos_empresa WHERE id=$1',[first.id])).rows[0].lineas[0].monto).toBe('1200.00');
 expect((await pool.query('SELECT lineas FROM presupuestos_empresa WHERE parent_id=$1',[first.id])).rows[0].lineas[0].monto).toBe('1500.00');
});
test('opens a new analysis version with the original snapshot and exposes its predecessor',async({page})=>{
 const name='Análisis '+randomUUID().slice(0,8),date=Date.now()-2000;
 const first=await command('analysis.save',{titulo:name,pregunta:'Qué sabemos',metodo:'Corte documentado',desde:date-86400000,hasta:date,fuentes:[],supuestos:{}});
 await login(page);await page.goto('/analisis');await page.locator('#analisis-'+first.id).getByRole('button',{name:'Revisar / nueva versión',exact:true}).click();
 const dialog=page.getByRole('dialog');await dialog.getByLabel('Conclusión',{exact:true}).fill('Revisión sobre el mismo corte');
 await dialog.getByRole('button',{name:'Guardar',exact:true}).click();await expect(dialog).toHaveCount(0);
 const rows=(await pool.query('SELECT snapshot FROM investigaciones WHERE id=$1 OR parent_id=$1',[first.id])).rows;expect(rows).toHaveLength(2);expect(rows[0].snapshot).toEqual(rows[1].snapshot);
 await expect(page.getByRole('link',{name:'Ver versión anterior',exact:true}).first()).toBeVisible();
});
test('registers acquired pregnancy and twins without mandatory tags or invented weights',async({page})=>{
 const tag='MADRE-'+randomUUID().slice(0,8),date=Date.now()-2000;
 await entry([tag],{sexo:'H',categoria:'Vaca',fecha:date});const mother=(await pool.query('SELECT id FROM animals WHERE id_caravana=$1',[tag.toUpperCase()])).rows[0].id;
 const cycle=await command('repro.acquired',{madre_id:mother,fecha:date+1,notas:'Certificado de compra'});
 await login(page);await page.goto('/reproduccion');await page.getByRole('button',{name:'Parto simple / múltiple',exact:true}).click();
 const dialog=page.getByRole('dialog');await dialog.getByLabel('Madre / ciclo preñado',{exact:true}).selectOption(String(cycle.id));
 await dialog.getByRole('button',{name:'Agregar otra cría',exact:true}).click();
 await dialog.getByLabel('Sexo de la cría',{exact:true}).nth(0).selectOption('H');await dialog.getByLabel('Sexo de la cría',{exact:true}).nth(1).selectOption('M');
 await dialog.getByRole('button',{name:'Guardar',exact:true}).click();await expect(dialog).toHaveCount(0);
 expect((await pool.query('SELECT count(*)::int n FROM repro_crias WHERE ciclo_id=$1',[cycle.id])).rows[0].n).toBe(2);
 expect((await pool.query('SELECT count(*)::int n FROM animals WHERE madre_id=$1 AND peso_actual IS NULL',[mother])).rows[0].n).toBe(2);
});
test('diagnoses discrepancies with an accountable review and keeps new pages inside mobile widths',async({page})=>{
 const id='review-'+randomUUID(),date=Date.now()-1000;
 await pool.query("INSERT INTO animals(id,id_caravana,sexo,categoria) VALUES($1,$1,'H','Vaca')",[id]);
 await pool.query("INSERT INTO eventos(id,animal_id,tipo,valor,timestamp) VALUES($1,$2,'PESO_ORIGEN_PENDIENTE',200,$3)",[id+'-weight',id,date]);
 await login(page);await page.goto('/config/operacion');
 await page.locator('[data-review-id="'+id+'-weight"]').getByRole('button',{name:'Asignar revisión',exact:true}).click();const dialog=page.getByRole('dialog');
 await dialog.getByLabel('Responsable',{exact:true}).selectOption(ADMIN);await dialog.getByLabel('Respaldo, diferencias y próximo paso',{exact:true}).fill('Verificar planilla original');
 await dialog.getByRole('button',{name:'Guardar',exact:true}).click();await expect(dialog).toHaveCount(0);
 for(const width of [360,390]){
  await page.setViewportSize({width,height:844});
  for(const route of ['/finanzas/presupuesto','/config/operacion']){
   expect((await page.goto(route))?.status()).toBe(200);await page.evaluate(()=>{document.documentElement.style.fontSize='20px';});
   await expect.poll(()=>page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBe(true);
  }
 }
});
test('corrects a mistaken birth from its actual animal history without deleting that history',async({page})=>{
 const tag=('ERROR-'+randomUUID().slice(0,8)).toUpperCase(),date=Date.now()-2000;
 await command('stock.movement',{tipo:'NACIMIENTO',caravanas:[tag],sexo:'H',categoria:'Ternera',kg:30,fecha:date});
 const animal=(await pool.query('SELECT id FROM animals WHERE id_caravana=$1',[tag])).rows[0];
 await login(page);await page.goto('/stock/'+animal.id);await page.getByRole('button',{name:'Corregir hecho de stock',exact:true}).click();
 const dialog=page.getByRole('dialog');await dialog.getByLabel('Motivo y respaldo de la corrección',{exact:true}).fill('Carga duplicada respaldada en planilla');
 await dialog.getByRole('button',{name:'Guardar',exact:true}).click();await expect(dialog).toHaveCount(0);
 expect((await pool.query('SELECT estado FROM animals WHERE id=$1',[animal.id])).rows[0].estado).toBe('DESCARTE');
 expect((await pool.query("SELECT count(*)::int n FROM eventos WHERE animal_id=$1 AND tipo='NACIMIENTO'",[animal.id])).rows[0].n).toBe(1);
});
test('corrects the complete twin birth from integrated management while preserving both identities',async({page})=>{
 const tag=('MADRE-REV-'+randomUUID().slice(0,8)).toUpperCase(),date=Date.now()-3000;
 await entry([tag],{sexo:'H',categoria:'Vaca',fecha:date});const mother=(await pool.query('SELECT id FROM animals WHERE id_caravana=$1',[tag])).rows[0].id;
 const cycle=await command('repro.acquired',{madre_id:mother,fecha:date+1,notas:'Compra respaldada'});
 await command('repro.birth',{id:cycle.id,fecha:date+2,crias:[{sexo:'H'},{sexo:'M'}]});
 await login(page);await page.goto('/gestion?vista=reproduccion');await page.locator('#ciclo-'+cycle.id).getByRole('button',{name:'Corregir parto completo',exact:true}).click();
 const dialog=page.getByRole('dialog');await dialog.getByLabel('Motivo y respaldo de la corrección',{exact:true}).fill('Parto atribuido a otra madre');
 await dialog.getByRole('button',{name:'Guardar',exact:true}).click();await expect(dialog).toHaveCount(0);
 expect((await pool.query('SELECT estado FROM repro_ciclos WHERE id=$1',[cycle.id])).rows[0].estado).toBe('PRENADA');
 expect((await pool.query('SELECT count(*)::int n FROM repro_crias WHERE ciclo_id=$1 AND anulado_en IS NOT NULL',[cycle.id])).rows[0].n).toBe(2);
});
