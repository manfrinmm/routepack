import { useState } from 'react'
import type { FormEvent } from 'react'

type Vehicle = { id: number; plate: string }
type Item = { id: number; orderNumber: string; addressId: number; label: string }
type Allocation = { vehicle_id: number; order_item_id: number; package_quantity: number; sequence: number }
type Destination = { address_id: number; packages: { order_item_id: number; package_quantity: number }[] }
export type AdjustmentRoute = { vehicle_id: number; stops: Destination[] }

export function ManualAdjustment({ vehicles, items, initial, busy, onSubmit }: {
  vehicles: Vehicle[]
  items: Item[]
  initial: Allocation[]
  busy: boolean
  onSubmit: (routes: AdjustmentRoute[]) => void
}) {
  const [lines, setLines] = useState(initial.map((line, id) => ({ ...line, id })))
  const [nextId, setNextId] = useState(initial.length)
  const [error, setError] = useState('')

  function update(id: number, patch: Partial<Allocation>) {
    setLines((current) => current.map((line) => line.id === id ? { ...line, ...patch } : line))
  }

  function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const groups = new Map<number, Map<number, Destination>>()
    for (const line of [...lines].sort((a, b) => a.sequence - b.sequence)) {
      const item = items.find((item) => item.id === line.order_item_id)
      if (!item) {
        setError('Selecione um item do pedido para cada alocação.')
        return
      }
      const stops = groups.get(line.vehicle_id) ?? new Map<number, Destination>()
      const stop = stops.get(item.addressId) ?? { address_id: item.addressId, packages: [] }
      const packageRow = stop.packages.find((row) => row.order_item_id === item.id)
      if (packageRow) packageRow.package_quantity += line.package_quantity
      else stop.packages.push({ order_item_id: item.id, package_quantity: line.package_quantity })
      stops.set(item.addressId, stop)
      groups.set(line.vehicle_id, stops)
    }
    if (groups.size === 0) {
      setError('Informe ao menos uma alocação.')
      return
    }
    setError('')
    onSubmit([...groups].map(([vehicle_id, stops]) => ({ vehicle_id, stops: [...stops.values()] })))
  }

  return <details className="adjustment">
    <summary>Ajustar alocação e ordem de paradas</summary>
    <form onSubmit={save}>
      <p className="muted">Altere o veículo, a quantidade ou a ordem. Linhas do mesmo endereço no mesmo veículo formam uma parada.</p>
      {lines.map((line) => <fieldset className="fields" key={line.id}>
        <legend>Alocação</legend>
        <label>Veículo <select value={line.vehicle_id} onChange={(event) => update(line.id, { vehicle_id: Number(event.target.value) })}>
          {vehicles.map((vehicle) => <option value={vehicle.id} key={vehicle.id}>{vehicle.plate}</option>)}
        </select></label>
        <label>Item <select value={line.order_item_id} onChange={(event) => update(line.id, { order_item_id: Number(event.target.value) })}>
          {items.map((item) => <option value={item.id} key={item.id}>Pedido {item.orderNumber} · {item.label}</option>)}
        </select></label>
        <label>Quantidade de embalagens <input type="number" min="1" step="1" value={line.package_quantity} required
          onChange={(event) => update(line.id, { package_quantity: Number(event.target.value) })} /></label>
        <label>Ordem da parada <input type="number" min="1" step="1" value={line.sequence} required
          onChange={(event) => update(line.id, { sequence: Number(event.target.value) })} /></label>
        <button type="button" className="secondary" onClick={() => setLines(lines.filter((other) => other.id !== line.id))}>Remover alocação</button>
      </fieldset>)}
      {error && <p role="alert">{error}</p>}
      <div className="actions">
        <button type="button" className="secondary" onClick={() => {
          if (!vehicles[0] || !items[0]) return
          setLines([...lines, { id: nextId, vehicle_id: vehicles[0].id, order_item_id: items[0].id, package_quantity: 1, sequence: 1 }])
          setNextId(nextId + 1)
        }}>Adicionar alocação</button>
        <button disabled={busy}>Criar versão ajustada</button>
      </div>
    </form>
  </details>
}
