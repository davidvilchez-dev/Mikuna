import type { RoutePoint } from './RouteMap'

export function RouteLegend({ points }: { points: RoutePoint[] }) {
  return (
    <div className="rm-legend" aria-hidden="true">
      {points.some((p) => p.kind === 'courier') && <span><i className="rm-l-courier" />Tú</span>}
      {points.some((p) => p.kind === 'pickup') && <span><i className="rm-l-pickup" />Recoger</span>}
      {points.some((p) => p.kind === 'dropoff') && <span><i className="rm-l-dropoff" />Entregar</span>}
    </div>
  )
}
