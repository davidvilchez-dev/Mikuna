import { apiRequest } from '../auth/auth-api'
import type { OrderStatus } from '../restaurant/orders-logic'
import type { CourierAction } from './courier-logic'
import type { Position } from './location-sender'

const BASE = '/api/courier'

/** AUTO: Mikuna te asigna el siguiente pedido. MANUAL: tú eliges de la lista de pedidos disponibles. */
export type AssignmentMode = 'AUTO' | 'MANUAL'

export interface Availability {
  available: boolean
  freeSince: string | null
  /** Servidores anteriores no lo envían: se toma como automático. */
  mode?: AssignmentMode
}

/** Pedido listo para recoger que el repartidor puede tomar (modo «elegir»). */
export interface AvailableDelivery {
  orderId: string
  restaurantName: string
  restaurantAddress: string | null
  restaurantZone: string | null
  deliveryStreet: string
  deliveryDistrict: string
  /** Lo que gana el repartidor por el envío. */
  deliveryFee: number
  /** Monto a cobrar si el pago es en efectivo; null si ya está pagado con tarjeta. */
  cashToCollect: number | null
  itemCount: number
  readyAt: string | null
  /** Puntos del local y de la entrega; nulos si no se marcaron en el mapa. */
  restaurantLatitude?: number | null
  restaurantLongitude?: number | null
  deliveryLatitude?: number | null
  deliveryLongitude?: number | null
}

export interface CourierDelivery {
  orderId: string
  status: OrderStatus
  restaurant: { name: string; address: string | null; zone: string | null; phone: string | null; latitude: number | null; longitude: number | null }
  delivery: {
    label: string | null
    street: string
    district: string
    reference: string | null
    phone: string | null
    /** Punto exacto que marcó el cliente en el mapa; los pedidos anteriores no lo tienen. */
    latitude: number | null
    longitude: number | null
  }
  lines: { productName: string; quantity: number }[]
  assignedAt: string | null
  /** Con CASH el repartidor cobra `total` al entregar; con CARD ya está pagado. */
  payment: { method: 'CARD' | 'CASH'; total: number }
  /** Otra persona que recibe el pedido, si el cliente la indicó. */
  receiver: { name: string; phone: string; note: string | null } | null
}

function headers(token: string): HeadersInit {
  return { Authorization: 'Bearer ' + token }
}

export function getAvailability(token: string): Promise<Availability> {
  return apiRequest(BASE + '/availability', { headers: headers(token) })
}

export function setAvailability(token: string, available: boolean): Promise<Availability> {
  return apiRequest(BASE + '/availability', {
    method: 'PUT',
    headers: { ...headers(token), 'Content-Type': 'application/json' },
    body: JSON.stringify({ available }),
  })
}

export function setAssignmentMode(token: string, mode: AssignmentMode): Promise<Availability> {
  return apiRequest(BASE + '/assignment-mode', {
    method: 'PUT',
    headers: { ...headers(token), 'Content-Type': 'application/json' },
    body: JSON.stringify({ mode }),
  })
}

/** Pedidos disponibles para tomar. Complementario: si el servidor no lo admite o falla, queda una lista vacía. */
export function listAvailableDeliveries(token: string): Promise<AvailableDelivery[]> {
  return apiRequest<AvailableDelivery[]>(BASE + '/deliveries/available', { headers: headers(token) }).catch(() => [])
}

/** Toma un pedido disponible; si otro repartidor se adelantó, el servidor responde 409. */
export function claimDelivery(token: string, orderId: string): Promise<CourierDelivery> {
  return apiRequest(BASE + '/deliveries/' + encodeURIComponent(orderId) + '/claim', { method: 'POST', headers: headers(token) })
}

/** Ubicación vigente del repartidor con una entrega en curso (RF-26); el servidor la asocia a su entrega. */
export function sendLocation(token: string, position: Position): Promise<void> {
  return apiRequest(BASE + '/location', {
    method: 'PUT',
    headers: { ...headers(token), 'Content-Type': 'application/json' },
    body: JSON.stringify(position),
  })
}

export function listDeliveries(token: string): Promise<CourierDelivery[]> {
  return apiRequest(BASE + '/deliveries', { headers: headers(token) })
}

/** Una acción sobre la entrega propia; solo el rechazo admite un motivo opcional. */
export function actOnDelivery(token: string, orderId: string, action: CourierAction, reason?: string, pin?: string): Promise<CourierDelivery> {
  const trimmed = reason?.trim()
  return apiRequest(BASE + '/deliveries/' + encodeURIComponent(orderId) + '/' + action, {
    method: 'POST',
    headers: { ...headers(token), 'Content-Type': 'application/json' },
    ...(action === 'reject' && trimmed ? { body: JSON.stringify({ reason: trimmed }) } : {}),
    ...(action === 'complete' ? { body: JSON.stringify({ pin }) } : {}),
  })
}
