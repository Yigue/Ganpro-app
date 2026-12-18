import {TradeHistory} from '@/components/movimientos/trade-history';
import {animalLabel} from '@/lib/stock/identity';
import {getLedger} from '@/lib/db/ledger';
import {businessToday} from '@/lib/calc/business-date';
import {selectOne} from '@/lib/db/client';
import { ConciliacionSection } from '@/components/movimientos/conciliacion-section';
import { DteSection } from '@/components/movimientos/dte-section';
import { HistorialTable, type FilaHistorial } from '@/components/movimientos/historial-section';
import { MovimientoForm } from '@/components/movimientos/movimiento-form';
import { PageHeader, Section } from '@/components/ui/section';
import { StatCard } from '@/components/ui/stat-card';
import { ejercicioDe } from '@/lib/calc/fechas';
import { fmtPct } from '@/lib/calc/format';
import { conciliar, ultimaActa } from '@/lib/calc/sigsa';
import { mortandad } from '@/lib/calc/stock';
import { canEdit, getSessionPerfil } from '@/lib/db/auth';
import {
  byId,
  getAnimals,
  getCategoriasConfig,
  getEstablecimiento,
  getEventos,
  getLotes,
  getMovimientosFinancieros,
  getPotreros,
  selectAll,
} from '@/lib/db/client';

export const metadata = { title: 'Movimientos y SIGSA' };

export default async function MovimientosPage({searchParams}:{searchParams:Promise<{linea?:string}>}) {
  const {linea:lineaId}=await searchParams;
  const [libro,linea]=await Promise.all([getLedger(businessToday().slice(0,7)),lineaId?selectOne('escenario_lineas',lineaId):Promise.resolve(null)]);
  const [animals, eventos, movimientos, movsFin, sigsa, lotes, potreros, config, est, perfil] = await Promise.all([
    getAnimals(),
    getEventos(),
    selectAll('animal_movements', { order: 'fecha', ascending: false }),
    getMovimientosFinancieros(),
    selectAll('sigsa_stock'),
    getLotes(),
    getPotreros(),
    getCategoriasConfig(),
    getEstablecimiento(),
    getSessionPerfil(),
  ]);

  const ahora = Date.now();
  const animalsById = byId(animals);
  const lotesById = byId(lotes);
  const potrerosById = byId(potreros);
  const nombre = (m: Map<string, { nombre: string }>, k: string | null) => (k ? (m.get(k)?.nombre ?? '?') : '—');
  const caravana = (id:string) => {const a=animalsById.get(id);return a?animalLabel(a):id;};

  const filas: FilaHistorial[] = [
    ...movimientos.map((m) => ({
      fecha: m.fecha,
      tipo: 'TRASLADO',
      animal: caravana(m.animal_id),
      detalle:
        m.potrero_origen_id !== m.potrero_destino_id
          ? `${nombre(potrerosById, m.potrero_origen_id)} → ${nombre(potrerosById, m.potrero_destino_id)}`
          : `Lote ${nombre(lotesById, m.lote_origen_id)} → ${nombre(lotesById, m.lote_destino_id)}`,
      dte: null,
    })),
    ...eventos
      .filter((e) => Boolean(e.tipo))
      .map((e) => ({ fecha: e.timestamp, tipo: e.tipo, animal: caravana(e.animal_id), detalle: [e.notas,e.valor!=null?`${e.valor}${['PESAJE','DESTETE'].includes(e.tipo)?' kg':''}`:null].filter(Boolean).join(' · '), dte: e.dte_numero })),
  ].sort((a, b) => b.fecha - a.fecha);

  const acta = ultimaActa(sigsa);
  const conciliacion = conciliar(animals, acta.filas);
  const ejercicio = ejercicioDe(ahora, est.inicio_ejercicio_mes);
  const enEjercicio = eventos.filter((e) => e.timestamp >= ejercicio.inicio);
  const editable = canEdit(perfil?.rol);

  const parties = await selectAll('terceros',{order:'nombre'});
  return (
    <>
      <PageHeader
        title="Movimientos y trazabilidad"
        description={`RENSPA ${est.renspa ?? '—'} · ventas, compras, muertes, nacimientos y traslados`}
        actions={editable && <MovimientoForm parties={parties} animals={animals} lotes={lotes} potreros={potreros} categorias={config} cuentas={perfil?.rol==='admin'?libro.cuentas:[]} linea={linea}/>}
      />
      <p className="rounded border bg-card p-3 text-sm">Registrá compras, ventas, muertes, nacimientos y traslados con «Registrar movimiento». Un parto declarado en Reproducción ya incorpora su cría: no vuelvas a cargar el nacimiento. Los traslados cambian la ubicación; las compras y ventas generan además su obligación en Finanzas.</p>
      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <StatCard label="Ventas del ejercicio" value={enEjercicio.filter((e) => e.tipo === 'VENTA').length} hint={`Cabezas · ejercicio ${ejercicio.label}`} />
        <StatCard label="Muertes del ejercicio" value={enEjercicio.filter((e) => e.tipo === 'MUERTE').length} hint="Cabezas" />
        <StatCard label="Mortandad" value={fmtPct(mortandad(animals, eventos, ejercicio.inicio, ejercicio.fin, ahora))} hint="Muertes / stock promedio" />
        <StatCard label="Traslados (30 días)" value={movimientos.filter((m) => m.fecha >= ahora - 30 * 86_400_000).length} />
      </div>
      <div className="grid gap-6 lg:grid-cols-5">
        <div className="lg:col-span-2">
          <ConciliacionSection
            filas={conciliacion}
            fecha={acta.fecha}
            acta={acta.acta}
            categorias={config.map((c) => c.categoria)}
            puedeEditar={editable}
          />
        </div>
        <Section title="Historial completo de stock" description="Altas, identificación, pesadas, nacimientos, bajas y traslados. Las operaciones declaradas en otros módulos aparecen acá; no las dupliques." className="lg:col-span-3" flush>
          <HistorialTable filas={filas} />
        </Section>
      </div>
      <TradeHistory movements={movsFin.filter(m=>['VENTA','COMPRA'].includes(m.categoria))}/>
      <DteSection movs={movsFin.filter((m) => m.dte_numero)} puedeEditar={editable} />
    </>
  );
}
