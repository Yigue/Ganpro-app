/** Let Next own the route boundary while the authenticated map snapshot is loading. */
export default function MapLoading() {
  return <div role="status" className="min-h-[480px] rounded-lg border p-4 sm:min-h-[600px]">
    Cargando potreros y mapa del establecimiento…
  </div>;
}
