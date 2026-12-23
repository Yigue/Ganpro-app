import { Simulador } from '@/components/costos/simulador';
import { Section } from '@/components/ui/section';
import type { PageData } from '@/lib/db/page-costos';
export function CostosView1({data}:{data:PageData}){const {directos,estructura,vientres,cohort,anual}=data;return <><Section title="Simulador de cría" description="Cuánto cambia el costo por kg y por ternero si mejora la preñez o sube la carga. Los costos del período se anualizan como supuesto. Los valores vacíos requieren carga manual antes de comparar.">
        <Simulador
          base={{
            vientres,
            prenezPct: cohort.pctPrenez,
            destetePct: cohort.cobertura === 100 && cohort.prenadas > 0 ? cohort.destetados / cohort.prenadas * 100 : null,
            pesoDesteteKg: cohort.destetados > 0 && !cohort.pesosFaltantes ? cohort.kgDestetados / cohort.destetados : null,
            costoDirectoVientre: Math.round(vientres ? anual(directos) / vientres : 0),
            estructura: Math.round(anual(estructura)),
          }}
        />
      </Section></>;}
