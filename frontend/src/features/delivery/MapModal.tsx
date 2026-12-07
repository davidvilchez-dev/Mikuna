import { Suspense, lazy, useEffect, useState, type ReactNode } from 'react'
import { Modal } from '../ui/Modal'
import { RouteLegend } from './RouteLegend'
import type { RoutePoint } from './RouteMap'
import './route-map.css'

const RouteMap = lazy(() => import('./RouteMap'))

interface MapModalProps {
  title: string
  points: RoutePoint[]
  onClose: () => void
  /** La leyenda está escrita para el repartidor; el cliente no la usa. */
  legend?: boolean
  /** Contenido bajo el mapa: direcciones y acciones. */
  children?: ReactNode
}

/** Mapa de la entrega en grande. */
export function MapModal({ title, points, onClose, legend = true, children }: MapModalProps) {
  // El mapa se crea cuando el diálogo ya está abierto: antes mide cero y encuadra mal.
  const [ready, setReady] = useState(false)
  useEffect(() => {
    const frame = requestAnimationFrame(() => setReady(true))
    return () => cancelAnimationFrame(frame)
  }, [])

  return (
    <Modal title={title} onClose={onClose} wide>
      {points.length === 0 ? (
        <p className="auth-hint">Este pedido no tiene puntos marcados en el mapa; usa las direcciones.</p>
      ) : (
        <div>
          {ready && (
            <Suspense fallback={<p className="auth-description" role="status">Cargando el mapa…</p>}>
              <RouteMap points={points} ariaLabel={title} className="cr-map-large" wheelZoom />
            </Suspense>
          )}
          {legend && <RouteLegend points={points} />}
        </div>
      )}
      {children}
    </Modal>
  )
}
