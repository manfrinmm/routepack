import { useState } from 'react'
import type { FormEvent } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { z } from 'zod'
import { api } from './api'
import type { Session } from './api'
import { RouteMap } from './RouteMap'
import { ManualAdjustment } from './ManualAdjustment'

const planSchema = z.object({ id: z.number(), name: z.string(), planning_date: z.string() })
const selectionSchema = planSchema.extend({ order_ids: z.array(z.number()), vehicle_ids: z.array(z.number()) })
const statuses = {
  complete: 'Completa', partial: 'Parcial', infeasible: 'Inviável', failed: 'Falha técnica', processing: 'Processando',
}
const versionSchema = z.object({
  id: z.number(), planning_id: z.number(), number: z.number(), status: z.enum(['complete', 'partial', 'infeasible', 'failed', 'processing']),
  approved_at: z.string().nullable(), error: z.string().nullable(),
})
const metric = z.union([z.number(), z.string()])
const detailSchema = versionSchema.extend({
  snapshot: z.object({
    depot: z.object({ latitude: z.number(), longitude: z.number() }),
    orders: z.array(z.object({ id: z.number(), address: z.object({ id: z.number() }),
      items: z.array(z.object({ id: z.number(), package_name: z.string() })) })),
    vehicles: z.array(z.object({ id: z.number(), plate: z.string() })),
  }),
  result: z.object({
  total_cost: metric, total_distance_km: metric, total_travel_time_min: metric,
  routes: z.array(z.object({
    vehicle_id: z.number(), estimated_cost: metric, total_distance_km: metric, estimated_travel_time_min: metric,
    total_weight_kg: metric, total_volume_m3: metric, weight_occupancy_pct: metric, volume_occupancy_pct: metric,
    encoded_polylines: z.array(z.string()).optional(), geometry_error: z.string().optional(), stops: z.array(z.object({
      address_id: z.number(), sequence: z.number(), orders: z.array(z.object({
        order_id: z.number(), packages: z.array(z.object({ order_item_id: z.number(), package_name: z.string(), package_quantity: z.number() })),
      })),
    })),
  })),
  unallocated_orders: z.array(z.object({ order_id: z.number(), order_item_id: z.number(), package_quantity: z.number(), reason_code: z.string() })),
}).nullable() })
const reasons: Record<string, string> = {
  ADDRESS_NOT_GEOCODED: 'Endereço sem coordenadas confirmadas',
  INVALID_PACKAGE_DATA: 'Dados inválidos da embalagem',
  PACKAGE_EXCEEDS_VEHICLE_CAPACITY: 'Embalagem excede a capacidade dos candidatos',
  ROUTE_NOT_FOUND: 'Não há trajeto rodoviário de ida e volta',
  NOT_ASSIGNED_BY_SOLVER: 'Não alocado pelo otimizador',
}
const orderSchema = z.object({ id: z.number(), order_number: z.string(), status: z.string() })
const vehicleSchema = z.object({ id: z.number(), plate: z.string(), active: z.boolean() })
const number = new Intl.NumberFormat('pt-BR', { maximumFractionDigits: 3 })
const money = new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' })

export function Planning({ session }: { session: Session }) {
  const cache = useQueryClient()
  const [planningId, setPlanningId] = useState<number>()
  const [versionId, setVersionId] = useState<number>()
  const [comparisonId, setComparisonId] = useState<number>()
  const [exportId, setExportId] = useState<number>()
  const [confirmPartial, setConfirmPartial] = useState(false)
  const dispatch = session.role === 'dispatch'
  const canApprove = session.role === 'coordinator' || session.role === 'administrator'
  const plans = useQuery({ queryKey: ['plans'], queryFn: () => api('/plannings', z.array(planSchema)), enabled: !dispatch })
  const selection = useQuery({ queryKey: ['planning', planningId], queryFn: () => api(`/plannings/${planningId}`, selectionSchema), enabled: !!planningId })
  const orders = useQuery({ queryKey: ['planning-orders'], queryFn: () => api('/orders', z.array(orderSchema)), enabled: !!planningId })
  const vehicles = useQuery({ queryKey: ['planning-vehicles'], queryFn: () => api('/vehicles', z.array(vehicleSchema)), enabled: !!planningId })
  const versions = useQuery({ queryKey: ['versions', planningId], queryFn: () => api(
    dispatch ? '/planning-versions/approved' : `/plannings/${planningId}/versions`, z.array(versionSchema),
  ), enabled: dispatch || !!planningId, refetchInterval: (query) => query.state.data?.some((version) => version.status === 'processing') ? 2_000 : false })
  const detail = useQuery({ queryKey: ['version', versionId], queryFn: () => api(`/planning-versions/${versionId}`, detailSchema),
    enabled: !!versionId, refetchInterval: (query) => query.state.data?.status === 'processing' ? 2_000 : false })
  const comparison = useQuery({ queryKey: ['version', comparisonId], queryFn: () => api(`/planning-versions/${comparisonId}`, detailSchema),
    enabled: !!comparisonId })

  const write = useMutation({
    mutationFn: ({ suffix, method = 'POST', body }: { suffix: string; method?: string; body?: unknown }) =>
      api(suffix, z.unknown(), { method, csrf: session.csrf_token, body }),
    onSuccess: async () => {
      await Promise.all(['plans', 'planning', 'versions', 'version'].map((key) => cache.invalidateQueries({ queryKey: [key] })))
    },
  })

  const exportCsv = useMutation({
    mutationFn: (id: number) => api(`/planning-versions/${id}/export`, z.object({ status: z.string() }),
      { method: 'POST', csrf: session.csrf_token }),
    onSuccess: async (_, id) => {
      setExportId(id)
      await cache.invalidateQueries({ queryKey: ['export', id] })
    },
  })
  const exportResult = useQuery({
    queryKey: ['export', exportId], enabled: exportId !== undefined && exportId === versionId,
    queryFn: async () => {
      const response = await fetch(`/api/v1/planning-versions/${exportId}/export`)
      if (response.status === 202) return null
      if (!response.ok) throw new Error(`Não foi possível gerar o romaneio (${response.status}).`)
      return response.blob()
    },
    refetchInterval: (query) => query.state.data === null ? 2_000 : false,
  })
  const selectedExport = exportId === versionId ? exportResult.data : undefined

  function download(blob: Blob) {
    const url = URL.createObjectURL(blob)
    const link = document.createElement('a')
    link.href = url
    link.download = `romaneio-${versionId}.csv`
    link.click()
    window.setTimeout(() => URL.revokeObjectURL(url), 1000)
  }

  function create(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const form = event.currentTarget
    write.mutate({ suffix: '/plannings', body: { planning: Object.fromEntries(new FormData(form)) } }, {
      onSuccess: (value) => {
        const plan = planSchema.safeParse(value)
        if (plan.success) selectPlanning(plan.data.id)
        form.reset()
      },
    })
  }

  function selectPlanning(id: number) {
    setPlanningId(id)
    setVersionId(undefined)
    setComparisonId(undefined)
    setConfirmPartial(false)
  }

  function toggle(kind: 'orders' | 'vehicles', id: number, checked: boolean) {
    const field = kind === 'orders' ? 'order_id' : 'vehicle_id'
    write.mutate({ suffix: `/plannings/${planningId}/${kind}${checked ? '' : `/${id}`}`,
      method: checked ? 'POST' : 'DELETE', body: checked ? { [field]: id } : undefined })
  }

  return <>
    {!dispatch && <section className="card">
      <h1>Planejamentos</h1>
      <form onSubmit={create}><div className="fields">
        <label>Nome <input name="name" required /></label>
        <label>Data <input name="planning_date" type="date" required /></label>
      </div><button disabled={write.isPending}>Criar planejamento</button></form>
      <ul>{plans.data?.map((plan) => <li key={plan.id}><button className="secondary" aria-pressed={planningId === plan.id}
        onClick={() => selectPlanning(plan.id)}>{plan.name} · {plan.planning_date}</button></li>)}</ul>
    </section>}
    {selection.data && <section className="card">
      <h2>{selection.data.name}</h2>
      <div className="fields">
        <fieldset><legend>Pedidos</legend>{orders.data?.filter((item) => item.status !== 'cancelled' || selection.data?.order_ids.includes(item.id)).map((item) => {
          const checked = selection.data.order_ids.includes(item.id)
          return <label className="choice" key={item.id}><input type="checkbox" checked={checked} disabled={write.isPending}
            onChange={(event) => toggle('orders', item.id, event.target.checked)} />{item.order_number}{item.status === 'cancelled' && ' (cancelado)'}</label>
        })}</fieldset>
        <fieldset><legend>Veículos candidatos</legend>{vehicles.data?.filter((item) => item.active || selection.data?.vehicle_ids.includes(item.id)).map((item) => {
          const checked = selection.data.vehicle_ids.includes(item.id)
          return <label className="choice" key={item.id}><input type="checkbox" checked={checked} disabled={write.isPending}
            onChange={(event) => toggle('vehicles', item.id, event.target.checked)} />{item.plate}{!item.active && ' (inativo)'}</label>
        })}</fieldset>
      </div>
      <button disabled={write.isPending} onClick={() => write.mutate({ suffix: `/plannings/${planningId}/optimize` })}>Executar otimização</button>
    </section>}
    {(dispatch || planningId) && <section className="card">
      <h2>{dispatch ? 'Versões aprovadas' : 'Histórico de versões'}</h2>
      {versions.data?.length === 0 && <p>Nenhuma versão.</p>}
      <ul>{versions.data?.map((version) => <li key={version.id}><button className="secondary"
        aria-pressed={versionId === version.id} onClick={() => { setVersionId(version.id); setComparisonId(undefined); setConfirmPartial(false) }}>
        Planejamento #{version.planning_id} · Versão {version.number} · {statuses[version.status]} {version.approved_at && '· Aprovada'}
      </button></li>)}</ul>
    </section>}
    {detail.data && <section className="card">
      <h2>Versão {detail.data.number} · {statuses[detail.data.status]}</h2>
      {detail.data.error && <p role="alert">{detail.data.error}</p>}
      <div className="actions">
        {!dispatch && detail.data.status !== 'processing' && <button className="secondary" disabled={write.isPending}
          onClick={() => write.mutate({ suffix: `/planning-versions/${versionId}/reoptimize` })}>Reotimizar</button>}
        {canApprove && !detail.data.approved_at && (detail.data.status === 'complete' || detail.data.status === 'partial') && <>
          {detail.data.status === 'partial' && <label className="choice"><input type="checkbox" checked={confirmPartial}
            onChange={(event) => setConfirmPartial(event.target.checked)} />Confirmo que há embalagens não alocadas</label>}
          <button disabled={write.isPending || (detail.data.status === 'partial' && !confirmPartial)}
            onClick={() => write.mutate({ suffix: `/planning-versions/${versionId}/approve`, body: { confirm_partial: confirmPartial } })}>Aprovar versão</button>
        </>}
        {detail.data.approved_at && (selectedExport ?
          <button onClick={() => download(selectedExport)}>Baixar romaneio CSV</button> :
          <button disabled={exportCsv.isPending || selectedExport === null} onClick={() => exportCsv.mutate(detail.data.id)}>
            {selectedExport === null ? 'Gerando romaneio…' : 'Gerar romaneio CSV'}</button>)}
      </div>
      {detail.data.result && <>
        <p>{number.format(Number(detail.data.result.total_distance_km))} km · {number.format(Number(detail.data.result.total_travel_time_min))} min · {money.format(Number(detail.data.result.total_cost))}</p>
        {!dispatch && <label>Comparar com outra versão
          <select value={comparisonId ?? ''} onChange={(event) => setComparisonId(Number(event.target.value) || undefined)}>
            <option value="">Selecione</option>
            {versions.data?.filter((item) => item.id !== versionId && ['complete', 'partial', 'infeasible'].includes(item.status))
              .map((item) => <option key={item.id} value={item.id}>Versão {item.number} · {statuses[item.status]}</option>)}
          </select>
        </label>}
        {comparison.data?.result && <p>Versão {comparison.data.number} · {statuses[comparison.data.status]}:
          {' '}{number.format(Number(comparison.data.result.total_distance_km))} km ·
          {' '}{number.format(Number(comparison.data.result.total_travel_time_min))} min ·
          {' '}{money.format(Number(comparison.data.result.total_cost))}
        </p>}
        {!dispatch && ['complete', 'partial'].includes(detail.data.status) && <ManualAdjustment key={versionId}
          vehicles={detail.data.snapshot.vehicles}
          items={detail.data.snapshot.orders.flatMap((order) => order.items.map((item) =>
            ({ id: item.id, orderId: order.id, addressId: order.address.id, label: item.package_name })))}
          initial={detail.data.result.routes.flatMap((route) => route.stops.flatMap((stop) =>
            stop.orders.flatMap((order) => order.packages.map((item) => ({ vehicle_id: route.vehicle_id,
              order_item_id: item.order_item_id, package_quantity: item.package_quantity, sequence: stop.sequence })))))}
          busy={write.isPending} onSubmit={(routes) => write.mutate({ suffix: `/planning-versions/${versionId}/adjustments`, body: { routes } })} />}
        {detail.data.result.routes.map((route) => <article key={route.vehicle_id}>
          <h3>Veículo #{route.vehicle_id}</h3>
          <p>{number.format(Number(route.total_weight_kg))} kg ({number.format(Number(route.weight_occupancy_pct))}%) ·
            {' '}{number.format(Number(route.total_volume_m3))} m³ ({number.format(Number(route.volume_occupancy_pct))}%) ·
            {' '}{number.format(Number(route.total_distance_km))} km ·
            {' '}{number.format(Number(route.estimated_travel_time_min))} min · {money.format(Number(route.estimated_cost))}</p>
          {route.geometry_error && <p>{route.geometry_error}</p>}
          {route.encoded_polylines && <RouteMap paths={route.encoded_polylines} depot={detail.data.snapshot.depot} />}
          <ol>{route.stops.map((stop) => <li key={stop.address_id}>Endereço #{stop.address_id}
            <ul>{stop.orders.map((order) => <li key={order.order_id}>Pedido #{order.order_id}: {order.packages.map((item) =>
              `${item.package_quantity} × ${item.package_name}`).join(', ')}</li>)}</ul></li>)}</ol>
        </article>)}
        {detail.data.result.unallocated_orders.length > 0 && <><h3>Pendências</h3><ul>
          {detail.data.result.unallocated_orders.map((item) => <li key={item.order_item_id}>
            Pedido #{item.order_id}: {item.package_quantity} embalagem(ns) · {reasons[item.reason_code] ?? item.reason_code}
          </li>)}
        </ul></>}
      </>}
    </section>}
    {[plans.error, selection.error, orders.error, vehicles.error, versions.error, detail.error, comparison.error, write.error, exportCsv.error, exportResult.error].map((error, index) =>
      error && <p key={index} role="alert">{error.message}</p>)}
  </>
}
