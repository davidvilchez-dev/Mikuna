import { toast, type TypeOptions } from 'react-toastify'

const LONG = 5000

/**
 * Un solo aviso por mensaje: si el mismo texto ya está en pantalla (p. ej. la persona repite la acción),
 * no se apila otro; se reinicia el tiempo del que ya se ve.
 */
function show(type: TypeOptions, message: string, autoClose: number) {
  const toastId = `${type}:${message}`
  if (toast.isActive(toastId)) {
    toast.update(toastId, { autoClose, progress: undefined })
    return
  }
  toast(message, { type, autoClose, toastId })
}

/** Las confirmaciones de éxito ya no se muestran (eran ruido): la propia pantalla cambia. Solo se avisan los errores. */
export function notifySuccess(message: string) {
  void message // sin aviso
}

export function notifyError(message: string) {
  show('error', message, LONG)
}

/** «Agregado al carrito»: el contador del carrito ya lo refleja, no se muestra aviso. */
export function notifyAddedToCart(...args: [productName: string, quantity?: number]) {
  void args // sin aviso
}
